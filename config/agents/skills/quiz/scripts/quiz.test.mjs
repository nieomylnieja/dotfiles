import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { watch } from 'node:fs';
import { mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const runner = fileURLToPath(new URL('./quiz.mjs', import.meta.url));
const fixture = {
  title: 'Cache quiz',
  secret: 'private grading notes',
  questions: [
    { id: 'q1', type: 'choice', prompt: 'Which status?', options: ['200', '201', '304', '404'], correctAnswer: 'C' },
    { id: 'q2', type: 'open', prompt: 'Explain cache validation.' },
  ],
};

async function session(t, quiz = fixture) {
  const stamp = new Date().toISOString().replaceAll(/[-:.]/g, '');
  const directory = await mkdtemp(join(tmpdir(), `quiz-test-${stamp}-`));
  t.after(() => rm(directory, { recursive: true, force: true }));
  await writeFile(join(directory, 'quiz.json'), JSON.stringify(quiz));
  await writeFile(join(directory, 'key.json'), 'private grading notes');
  return directory;
}

function launch(t, directory, args = [], env = {}) {
  const child = spawn(process.execPath, [runner, directory, ...args], {
    stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...process.env, ...env },
  });
  const done = once(child, 'exit');
  t.after(async () => {
    if (child.exitCode === null && child.signalCode === null) child.kill('SIGTERM');
    await done;
  });
  let errors = '';
  child.stderr.on('data', (chunk) => { errors += chunk; });
  const lines = createInterface({ input: child.stdout });
  const ready = new Promise((accept, reject) => {
    lines.on('line', (line) => { if (line.startsWith('Quiz URL: ')) accept(line.slice(10)); });
    child.once('exit', () => reject(new Error(errors || 'Runner stopped before readiness.')));
  });
  return { child, done, ready, errors: () => errors };
}

function submit(url, answers, origin = new URL(url).origin) {
  return fetch(`${url}submit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: origin },
    body: JSON.stringify({ answers }),
  });
}

test('a full quiz saves choices and explanations, keeps the key private, and stops', { timeout: 10000 }, async (t) => {
  const directory = await session(t);
  const process = launch(t, directory);
  const url = await process.ready;
  assert.match(await (await fetch(url)).text(), /Submit quiz/);
  const publicData = await (await fetch(`${url}quiz`)).json();
  assert.equal(publicData.secret, undefined);
  assert.equal(publicData.questions[0].correctAnswer, undefined);
  assert.equal((await fetch(`${url}key.json`)).status, 404);
  await assert.rejects(stat(join(directory, 'answers.json')), { code: 'ENOENT' });
  const answers = [
    { questionId: 'q1', answer: 'C' },
    { questionId: 'q2', answer: 'The server checks the validator.\nA matching representation can return 304.' },
  ];
  const response = await submit(url, answers);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { saved: true });
  assert.deepEqual(await process.done, [0, null]);
  const saved = JSON.parse(await readFile(join(directory, 'answers.json'), 'utf8'));
  assert.deepEqual(saved.answers, answers);
  assert.equal(saved.title, fixture.title);
  assert.ok(Number.isFinite(Date.parse(saved.submittedAt)));
  assert.equal((await stat(join(directory, 'answers.json'))).mode & 0o777, 0o600);
  await assert.rejects(fetch(url));
});

test('invalid or foreign submissions fail without preventing a valid submission', { timeout: 10000 }, async (t) => {
  const directory = await session(t);
  const process = launch(t, directory);
  const url = await process.ready;
  const blanks = [{ questionId: 'q1', answer: null }, { questionId: 'q2', answer: null }];
  assert.equal((await submit(url, blanks, 'https://other.example')).status, 403);
  assert.equal((await submit(url, [{ questionId: 'q1', answer: 'E' }, blanks[1]])).status, 400);
  assert.equal((await submit(url, [blanks[0], blanks[0]])).status, 400);
  assert.equal((await submit(url, [{ questionId: 'unknown', answer: null }, blanks[1]])).status, 400);
  assert.equal((await submit(url, blanks.slice(0, 1))).status, 400);
  assert.equal((await submit(url, [blanks[0], { questionId: 'q2', answer: 'a'.repeat(1024 * 1024) }])).status, 413);
  assert.equal((await submit(url, blanks)).status, 200);
  assert.deepEqual(await process.done, [0, null]);
  assert.deepEqual(JSON.parse(await readFile(join(directory, 'answers.json'), 'utf8')).answers, blanks);
});

test('--open passes the quiz URL to the browser opener', { timeout: 10000 }, async (t) => {
  const directory = await session(t);
  const capture = join(directory, 'opened-url');
  await writeFile(join(directory, 'xdg-open'), [
    `#!${process.execPath}`,
    'const fs = require("node:fs");',
    'fs.writeFileSync(process.env.QUIZ_OPEN_CAPTURE + ".tmp", process.argv[2]);',
    'fs.renameSync(process.env.QUIZ_OPEN_CAPTURE + ".tmp", process.env.QUIZ_OPEN_CAPTURE);',
  ].join('\n'), { mode: 0o700 });
  const opened = new Promise((accept, reject) => {
    const watcher = watch(directory, (_event, filename) => {
      if (filename === 'opened-url') {
        watcher.close();
        accept(readFile(capture, 'utf8'));
      }
    });
    watcher.on('error', reject);
    t.after(() => watcher.close());
  });
  const running = launch(t, directory, ['--open'], {
    PATH: `${directory}:${process.env.PATH}`,
    QUIZ_OPEN_CAPTURE: capture,
  });
  const url = await running.ready;
  assert.equal(await opened, url);
  const response = await submit(url, [{ questionId: 'q1', answer: 'B' }, { questionId: 'q2', answer: null }]);
  assert.equal(response.status, 200);
  assert.deepEqual(await running.done, [0, null]);
});

test('existing answers survive both startup and a conflicting write after startup', { timeout: 10000 }, async (t) => {
  const directory = await session(t);
  const process = launch(t, directory);
  const url = await process.ready;
  await writeFile(join(directory, 'answers.json'), 'original answers');
  const response = await submit(url, [{ questionId: 'q1', answer: 'A' }, { questionId: 'q2', answer: null }]);
  assert.equal(response.status, 500);
  assert.deepEqual(await process.done, [1, null]);
  assert.match(process.errors(), /EEXIST/);
  assert.equal(await readFile(join(directory, 'answers.json'), 'utf8'), 'original answers');
  const retry = launch(t, directory);
  await assert.rejects(retry.ready, /answers.json already exists/);
  assert.deepEqual(await retry.done, [1, null]);
});

test('bad quizzes fail before serving, and cancellation leaves no answer file', { timeout: 10000 }, async (t) => {
  const invalidDirectory = await session(t, { ...fixture, questions: [fixture.questions[0], fixture.questions[0]] });
  const invalid = launch(t, invalidDirectory);
  await assert.rejects(invalid.ready, /unique ID/);
  assert.deepEqual(await invalid.done, [1, null]);
  const directory = await session(t);
  const process = launch(t, directory);
  const url = await process.ready;
  process.child.kill('SIGINT');
  assert.deepEqual(await process.done, [130, null]);
  await assert.rejects(stat(join(directory, 'answers.json')), { code: 'ENOENT' });
  await assert.rejects(fetch(url));
});

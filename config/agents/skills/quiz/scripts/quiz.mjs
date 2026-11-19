import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { lstat, readFile, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { join, resolve } from 'node:path';

const letters = ['A', 'B', 'C', 'D'];
const bodyLimit = 1024 * 1024;

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function publicQuiz(input) {
  const text = (value) => typeof value === 'string' && value.trim().length > 0;
  if (!input || !text(input.title) || !Array.isArray(input.questions) || !input.questions.length) {
    throw new Error('quiz.json needs a title and at least one question.');
  }
  const ids = new Set();
  const questions = input.questions.map((question) => {
    if (!question || !text(question.id) || ids.has(question.id) || !text(question.prompt)) {
      throw new Error('Each question needs a unique ID and a prompt.');
    }
    ids.add(question.id);
    const result = { id: question.id, type: question.type, prompt: question.prompt };
    if (question.type === 'choice') {
      if (!Array.isArray(question.options) || question.options.length !== 4 || !question.options.every(text)) {
        throw new Error(`Question ${question.id} needs four nonempty options.`);
      }
      result.options = question.options;
    } else if (question.type !== 'open') {
      throw new Error(`Question ${question.id} must have type choice or open.`);
    }
    return result;
  });
  return { title: input.title, description: typeof input.description === 'string' ? input.description : '', questions };
}

function readBody(request) {
  return new Promise((accept, reject) => {
    let size = 0;
    const chunks = [];
    request.on('data', (chunk) => {
      size += chunk.length;
      if (size > bodyLimit) reject(new RequestError(413, 'Answers exceed the 1 MiB submission limit.'));
      else chunks.push(chunk);
    });
    request.on('error', reject);
    request.on('aborted', () => reject(new RequestError(400, 'Submission interrupted.')));
    request.on('end', () => {
      try {
        accept(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(new RequestError(400, 'Invalid answer JSON.'));
      }
    });
  });
}

function checkedAnswers(input, quiz) {
  if (!Array.isArray(input?.answers) || input.answers.length !== quiz.questions.length) {
    throw new RequestError(400, 'Submit one entry for every question, with null for blank answers.');
  }
  const answers = new Map();
  for (const item of input.answers) {
    if (!item || typeof item.questionId !== 'string' || answers.has(item.questionId)) {
      throw new RequestError(400, 'Answer IDs must be unique question IDs.');
    }
    answers.set(item.questionId, item.answer);
  }
  return quiz.questions.map((question) => {
    let answer = answers.get(question.id);
    if (answer !== null && (typeof answer !== 'string' || (question.type === 'choice' && !letters.includes(answer)))) {
      throw new RequestError(400, `Invalid answer for ${question.id}.`);
    }
    if (typeof answer === 'string' && !answer.trim()) answer = null;
    return { questionId: question.id, answer };
  });
}

async function main() {
  const [directory, flag, ...extra] = process.argv.slice(2);
  if (!directory || directory.startsWith('--') || extra.length || (flag && flag !== '--open')) {
    throw new Error('Usage: node quiz.mjs <session-directory> [--open]');
  }
  const session = resolve(directory);
  const output = join(session, 'answers.json');
  try {
    await lstat(output);
    throw new Error('answers.json already exists. Use a fresh session directory.');
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  const quiz = publicQuiz(JSON.parse(await readFile(join(session, 'quiz.json'), 'utf8')));
  const page = await readFile(new URL('../assets/quiz.html', import.meta.url));
  const base = `/${randomBytes(24).toString('hex')}/`;
  let origin;
  let submitted = false;
  const server = createServer(async (request, response) => {
    const send = (status, data, type = 'application/json') => {
      response.writeHead(status, {
        'Content-Type': `${type}; charset=utf-8`,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Referrer-Policy': 'no-referrer',
        'Content-Security-Policy': "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'",
      });
      response.end(type === 'application/json' ? JSON.stringify(data) : data);
    };
    try {
      // Keep other websites from reading or submitting to this local session.
      if (request.headers.host !== new URL(origin).host || (request.headers.origin && request.headers.origin !== origin)) {
        throw new RequestError(403, 'This quiz only accepts requests from its own local page.');
      }
      if (request.method === 'GET' && request.url === base) return send(200, page, 'text/html');
      if (request.method === 'GET' && request.url === `${base}quiz`) return send(200, quiz);
      if (request.method !== 'POST' || request.url !== `${base}submit`) throw new RequestError(404, 'Not found.');
      if (request.headers['content-type'] !== 'application/json') throw new RequestError(415, 'Submit answers as application/json.');
      const answers = checkedAnswers(await readBody(request), quiz);
      if (submitted) throw new RequestError(409, 'This quiz has already been submitted.');
      submitted = true;
      await writeFile(output, `${JSON.stringify({ title: quiz.title, submittedAt: new Date().toISOString(), answers }, null, 2)}\n`, { flag: 'wx', mode: 0o600 });
      send(200, { saved: true });
      console.log(`Answers saved: ${output}`);
      server.close();
    } catch (error) {
      if (error instanceof RequestError) send(error.status, { error: error.message });
      else {
        console.error(`Quiz failed: ${error.message}`);
        send(500, { error: 'Could not save answers. Keep this page open and return to the conversation for help.' });
        process.exitCode = 1;
        server.close();
      }
    }
  });
  await new Promise((accept, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', accept);
  });
  origin = `http://127.0.0.1:${server.address().port}`;
  const url = `${origin}${base}`;
  console.log(`Quiz URL: ${url}`);
  for (const [signal, code] of [['SIGINT', 130], ['SIGTERM', 143]]) {
    process.once(signal, () => {
      console.error('Quiz cancelled.');
      process.exitCode = code;
      server.close();
      server.closeAllConnections();
    });
  }
  if (flag === '--open') {
    const browser = spawn('xdg-open', [url], { stdio: 'ignore' });
    browser.on('error', (error) => console.error(`Could not open browser: ${error.message}. Open the quiz URL manually.`));
    browser.on('exit', (code) => {
      if (code) console.error(`Browser opener exited with code ${code}. Open the quiz URL manually.`);
    });
    browser.unref();
  }
}

main().catch((error) => {
  console.error(`Quiz failed: ${error.message}`);
  process.exitCode = 1;
});

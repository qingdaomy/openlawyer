#!/usr/bin/env node
// OpenLawyer local MCP server (stdio, newline-delimited JSON-RPC).
// Exposes tools the LLM is not good at: legal search, web search, cover and video generation.
import readline from 'readline';
import { execFile } from 'child_process';
import { promisify } from 'util';
import fs from 'fs';
import os from 'os';
import path from 'path';

const exec = promisify(execFile);
const home = os.homedir();
const appSupport = path.join(home, 'Library/Application Support/OpenLawyer');
const legalDB = fs.existsSync(path.join(appSupport, 'legal/laws.db'))
  ? path.join(appSupport, 'legal/laws.db')
  : path.join(home, 'Desktop/OpenLawyer/tools/legal-kb/data/laws.db');
const videoTool = path.join(appSupport, 'tools/make_video.py');
const mediaDir = path.join(appSupport, 'media');
fs.mkdirSync(mediaDir, { recursive: true });

const tools = [
  {
    name: 'search_legal',
    description: '在本地离线中国法规库中检索法条，返回法规名、条号、时效状态和条文。',
    inputSchema: {
      type: 'object',
      properties: { query: { type: 'string' }, limit: { type: 'number' } },
      required: ['query']
    }
  },
  {
    name: 'web_search',
    description: '联网搜索最新新闻、案件和热点，返回标题、摘要和来源链接。',
    inputSchema: {
      type: 'object',
      properties: { query: { type: 'string' }, limit: { type: 'number' } },
      required: ['query']
    }
  },
  {
    name: 'generate_cover',
    description: '生成竖版法律科普封面图，支持传入文字提示；返回本地 PNG 路径。',
    inputSchema: {
      type: 'object',
      properties: { prompt: { type: 'string' } },
      required: ['prompt']
    }
  },
  {
    name: 'generate_video',
    description: '用本地 TTS 和图文卡生成竖版短视频，返回 MP4 路径和时长。',
    inputSchema: {
      type: 'object',
      properties: {
        title: { type: 'string' },
        script: { type: 'string' },
        voice: { type: 'string' },
        rate: { type: 'number' }
      },
      required: ['title', 'script']
    }
  }
];

function escapeSQL(value) {
  return String(value).replace(/'/g, "''");
}

function wrap(text, width = 14) {
  const clean = String(text).replace(/\s+/g, '');
  const lines = [];
  for (let i = 0; i < clean.length && lines.length < 7; i += width) {
    lines.push(clean.slice(i, i + width));
  }
  return lines.join('\n');
}

async function searchLegal(args) {
  const query = String(args.query || '').trim();
  if (!query) throw new Error('query required');
  const limit = Math.min(Number(args.limit) || 10, 30);
  const pattern = `%${escapeSQL(query)}%`;
  const sql = `SELECT law_name, article_no, article_text, status FROM articles WHERE article_text LIKE '${pattern}' OR law_name LIKE '${pattern}' ORDER BY law_name, article_no_arabic LIMIT ${limit};`;
  try {
    const { stdout } = await exec('sqlite3', ['-json', legalDB, sql], { maxBuffer: 8 * 1024 * 1024 });
    const rows = stdout.trim() ? JSON.parse(stdout) : [];
    return rows.map(row => `《${row.law_name}》${row.article_no}（${row.status}）\n${row.article_text}`).join('\n\n') || '没有匹配法条';
  } catch (error) {
    return `法规库查询失败：${String(error.message || error)}`;
  }
}

async function webSearch(args) {
  const query = String(args.query || '').trim();
  if (!query) throw new Error('query required');
  const limit = Math.min(Number(args.limit) || 5, 8);
  const url = `https://www.bing.com/search?q=${encodeURIComponent(query)}&setlang=zh-Hans&mkt=zh-CN&count=10`;
  const response = await fetch(url, {
    headers: {
      'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36'
    }
  });
  const html = await response.text();
  const chunks = html.split('<li class="b_algo"').slice(1);
  const results = [];
  for (const chunk of chunks) {
    const titleMatch = chunk.match(/<h2[^>]*>.*?<a[^>]*href="([^"]+)"[^>]*>(.*?)<\/a>/s);
    if (!titleMatch) continue;
    const snippetMatch = chunk.match(/<p[^>]*>(.*?)<\/p>/s);
    const clean = value => value
      .replace(/<[^>]+>/g, '')
      .replace(/&amp;/g, '&')
      .replace(/&quot;/g, '"')
      .replace(/&#39;/g, "'")
      .trim();
    results.push(`- ${clean(titleMatch[2])}\n  ${snippetMatch ? clean(snippetMatch[1]).slice(0, 240) : ''}\n  ${titleMatch[1]}`);
    if (results.length >= limit) break;
  }
  return results.join('\n') || '没有搜索结果';
}

async function generateCover(args) {
  const prompt = String(args.prompt || '法律服务').trim();
  const textFile = path.join(os.tmpdir(), `openlawyer-cover-${Date.now()}.txt`);
  fs.writeFileSync(textFile, wrap(prompt));
  const out = path.join(mediaDir, `cover-mcp-${Date.now()}.png`);
  await exec('ffmpeg', [
    '-y', '-v', 'error',
    '-f', 'lavfi', '-i', 'color=c=0x0C0D10:s=1080x1350:d=1',
    '-vf', `drawtext=font='PingFang SC':textfile='${textFile}':fontcolor=white:fontsize=76:line_spacing=20:x=(w-text_w)/2:y=(h-text_h)/2`,
    '-frames:v', '1', out
  ]);
  fs.unlinkSync(textFile);
  return out;
}

async function generateVideo(args) {
  if (!fs.existsSync(videoTool)) throw new Error(`video tool missing: ${videoTool}`);
  const out = path.join(mediaDir, `video-mcp-${Date.now()}.mp4`);
  const commandArgs = [
    videoTool,
    '--title', String(args.title || '内容成片'),
    '--script', String(args.script || ''),
    '--out', out
  ];
  if (args.voice) commandArgs.push('--voice', String(args.voice));
  if (args.rate) commandArgs.push('--rate', String(args.rate));
  const { stdout } = await exec('/usr/bin/python3', commandArgs, { maxBuffer: 4 * 1024 * 1024 });
  return `${out}\n${stdout.trim()}`;
}

async function callTool(name, args) {
  switch (name) {
    case 'search_legal': return searchLegal(args);
    case 'web_search': return webSearch(args);
    case 'generate_cover': return generateCover(args);
    case 'generate_video': return generateVideo(args);
    default: throw new Error(`unknown tool: ${name}`);
  }
}

function reply(payload) {
  process.stdout.write(`${JSON.stringify(payload)}\n`);
}

const rl = readline.createInterface({ input: process.stdin, terminal: false });
rl.on('line', async line => {
  if (!line.trim()) return;
  let message;
  try {
    message = JSON.parse(line);
  } catch {
    return;
  }
  const { id, method, params } = message;
  try {
    if (method === 'initialize') {
      reply({
        jsonrpc: '2.0', id,
        result: {
          protocolVersion: '2024-11-05',
          capabilities: { tools: {} },
          serverInfo: { name: 'openlawyer-local', version: '0.1.0' }
        }
      });
      return;
    }
    if (method === 'notifications/initialized') return;
    if (method === 'tools/list') {
      reply({ jsonrpc: '2.0', id, result: { tools } });
      return;
    }
    if (method === 'tools/call') {
      const name = params?.name;
      const args = params?.arguments || {};
      const text = await callTool(name, args);
      reply({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: String(text) }] } });
      return;
    }
    reply({ jsonrpc: '2.0', id, error: { code: -32601, message: `method not found: ${method}` } });
  } catch (error) {
    reply({ jsonrpc: '2.0', id, error: { code: -32000, message: String(error.message || error) } });
  }
});

console.error('OpenLawyer MCP server ready');

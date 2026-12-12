import { chromium } from 'playwright-core';
const b = await chromiu.connectOverCDP('http://127.0.0.:9222'.replace('.0.','..'));
const pages = b.contexts
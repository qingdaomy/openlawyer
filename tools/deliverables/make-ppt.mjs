// 生成律师个人介绍 PPTX
import pptxgen from 'pptxgenjs';
import fs from 'fs';
import os from 'os';
import path from 'path';

const args = {};
for (let i = 2; i < process.argv.length; i += 2) {
  args[process.argv[i].replace(/^--/, '')] = process.argv[i + 1];
}

const title = args.title || '律师个人介绍';
const name = args.name || '律师';
const firm = args.firm || '';
const areas = (args.areas || '公司商事、劳动用工、合同审查').split(/[、,，]/).filter(Boolean);
const out = args.out || path.join(os.homedir(), 'Library/Application Support/OpenLawyer/deliverables', `profile-${Date.now()}.pptx`);
fs.mkdirSync(path.dirname(out), { recursive: true });

const pptx = new pptxgen();
pptx.layout = 'LAYOUT_WIDE';
pptx.author = name;
pptx.subject = title;
pptx.title = title;
pptx.company = firm;

const dark = '0C0D10';
const panel = '15181E';
const accent = '8B9DFF';
const text = 'E7EAF0';
const muted = '8D95A5';

function background(slide) {
  slide.background = { color: dark };
}

function titleSlide() {
  const slide = pptx.addSlide();
  background(slide);
  slide.addShape(pptx.ShapeType.rect, { x: 0.8, y: 1.45, w: 0.08, h: 1.25, fill: { color: accent } });
  slide.addText(title, {
    x: 1.1, y: 1.15, w: 11.2, h: 1.4,
    fontFace: 'PingFang SC', fontSize: 38, bold: true, color: text
  });
  slide.addText(`${name}${firm ? ' · ' + firm : ''}`, {
    x: 1.1, y: 2.55, w: 11, h: 0.6,
    fontFace: 'PingFang SC', fontSize: 18, color: muted
  });
  slide.addText('专业 · 务实 · 可执行', {
    x: 1.1, y: 5.9, w: 10, h: 0.5,
    fontFace: 'PingFang SC', fontSize: 13, color: accent
  });
}

function contentSlide(heading, bullets) {
  const slide = pptx.addSlide();
  background(slide);
  slide.addText(heading, {
    x: 0.8, y: 0.55, w: 11.5, h: 0.7,
    fontFace: 'PingFang SC', fontSize: 28, bold: true, color: text
  });
  slide.addShape(pptx.ShapeType.line, {
    x: 0.8, y: 1.25, w: 11.4, h: 0,
    line: { color: accent, width: 1.5 }
  });
  slide.addText(
    bullets.map(item => ({ text: item, options: { bullet: { code: '25CF' }, color: text } })),
    {
      x: 1.0, y: 1.7, w: 11.0, h: 4.9,
      fontFace: 'PingFang SC', fontSize: 18, color: text,
      breakLine: true, paraSpaceAfter: 12
    }
  );
}

titleSlide();
contentSlide('关于我', [
  `${name}${firm ? '，' + firm : ''}`,
  `主要执业方向：${areas.join('、')}`,
  '关注企业日常经营中的合同、用工与合规问题',
  '把复杂法律问题讲清楚，把方案落到可执行步骤'
]);
contentSlide('服务内容', [
  '常年法律顾问：合同审查、用工制度、日常咨询',
  '专项法律服务：交易结构、合规梳理、风险处置',
  '争议解决：仲裁与诉讼方案评估、证据梳理',
  '法律培训：面向管理层与业务团队'
]);
contentSlide('服务流程', [
  '01 需求沟通：明确目标、时间与交付物',
  '02 材料审阅：梳理事实、合同与证据',
  '03 方案输出：风险分级、路径比较、行动清单',
  '04 落地跟进：修改、谈判、执行与复盘'
]);
contentSlide('为什么选择我', [
  '以业务结果为导向，不只给法条结论',
  '复杂问题拆成可执行步骤',
  '交付物结构化，便于管理层决策',
  '重视保密与利益冲突审查'
]);
contentSlide('联系方式', [
  `律师：${name}`,
  firm ? `律所：${firm}` : '',
  args.phone ? `电话：${args.phone}` : '',
  args.email ? `邮箱：${args.email}` : '',
  '扫码或添加微信，获取一次初步沟通'
].filter(Boolean));

await pptx.writeFile({ fileName: out });
console.log(out);

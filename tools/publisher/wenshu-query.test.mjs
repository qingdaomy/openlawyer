import test from 'node:test';
import assert from 'node:assert/strict';
import { sanitizeQuery, normalizeParams } from './wenshu-query.mjs';

test('dev mode: conversation around cause and region is removed', () => {
  assert.equal(sanitizeQuery('帮我查一下山东省近两年招摇撞骗罪的案例', '招摇撞骗罪', 2), '');
});

test('dev mode: long narrative keeps legal facts only', () => {
  assert.equal(
    sanitizeQuery('我是山东的律师，当事人冒充国企高管骗了女方几十万，想看看最近两年有没有类似的判例', '', 2),
    '冒充 国企'
  );
});

test('dev mode: manual keyword lists are preserved', () => {
  assert.equal(sanitizeQuery('竞业限制 劳动合同'), '竞业限制 劳动合同');
  assert.equal(sanitizeQuery('违约金过高 调整'), '违约金过高 调整');
});

test('dev mode: factual keywords survive chat framing', () => {
  assert.equal(
    sanitizeQuery('我有个客户，去年在青岛因为帮人转账被定为帮信罪，想找几个类似案例看看法院怎么判的', '帮助信息网络犯罪活动罪', 2),
    '转账'
  );
  assert.equal(sanitizeQuery('当事人被控职务侵占，公司在北京，金额大概两百万，有没有判缓刑的案例', '职务侵占罪', 2), '缓刑');
  assert.equal(sanitizeQuery('请问有没有关于竞业限制的案例，最好是员工跳槽到竞争对手的', '竞业限制纠纷', 2), '竞业限制 跳槽');
});

test('dev mode: dirty model query is reduced to at most two legal keywords', () => {
  assert.equal(sanitizeQuery('冒充 国企 高管 骗取 女性', '招摇撞骗罪', 2), '冒充 国企');
  assert.equal(sanitizeQuery('帮我查一下 山东省 青岛市 近两年 合同纠纷 案例'), '');
});

test('dev mode: normalizeParams cleans legacy/client params end to end', () => {
  const result = normalizeParams({
    query: '帮我查一下山东省近两年招摇撞骗罪的案例',
    cause: '招摇撞骗罪（冒充国企高管骗色）',
    province: '山东',
    dateFrom: '2024年1月1日',
    dateTo: '2026/12/20',
    caseType: '刑事案件',
    documentType: '判决书',
  });
  assert.equal(result.query, '冒充 国企');
  assert.equal(result.cause, '招摇撞骗罪');
  assert.equal(result.province, '山东省');
  assert.equal(result.dateFrom, '2024-01-01');
  assert.equal(result.dateTo, '2026-12-20');
  assert.equal(result.caseType, '02');
  assert.equal(result.documentType, '01');
});

test('dev mode: normalizeParams canonicalizes city, cause abbreviation and picks province', () => {
  const result = normalizeParams({
    query: '帮信罪 转账 跑分 银行卡',
    cause: '帮信罪',
    city: '青岛',
    dateFrom: '近两年',
  });
  assert.equal(result.query, '转账 跑分 银行卡');
  assert.equal(result.cause, '帮助信息网络犯罪活动罪');
  assert.equal(result.city, '青岛市');
  assert.equal(result.province, '山东省');
  assert.equal(result.dateFrom, undefined);
});

test('dev mode: normalizeParams leaves clean keyword query untouched', () => {
  const result = normalizeParams({ query: '竞业限制 劳动合同', keywordScope: '全文' });
  assert.equal(result.query, '竞业限制 劳动合同');
  assert.equal(result.cause, undefined);
  assert.equal(result.keywordScope, '全文');
});

test('party, law firm and lawyer names are preserved and not treated as region', () => {
  const result = normalizeParams({
    query: '郑振律师 青岛泰基置业有限公司 案件情况',
    party: '青岛泰基置业有限公司',
    lawFirm: '山东天颐临律师事务所',
    lawyer: '郑振',
    province: '山东省',
    city: '青岛市',
  });
  assert.equal(result.party, '青岛泰基置业有限公司');
  assert.equal(result.lawFirm, '山东天颐临律师事务所');
  assert.equal(result.lawyer, '郑振');
  assert.ok(result.query.includes('泰基置业'), '公司名应转为核心字号进入全文检索');
  // 旧版客户端/模型可能带进来的地域由 Swift 端主体检索规则处理；脚本层不清空调用方明确字段，
  // 但这里验证字段本身不会被误删（含“有/律师”等字的合法机构名）。
  assert.equal(result.province, '山东省');
  assert.equal(result.city, '青岛市');
});

test('company party alone becomes core keyword instead of broken party filter', () => {
  const result = normalizeParams({ party: '青岛泰基置业有限公司', limit: 5 });
  assert.equal(result.query, '泰基置业');
  assert.equal(result.party, '青岛泰基置业有限公司');
});

test('lawyer + company query builds searchable full-text combo without city', () => {
  const result = normalizeParams({
    query: '郑振律师 青岛泰基置业有限公司 案件情况',
    lawyer: '郑振',
    party: '青岛泰基置业有限公司',
    limit: 10,
  });
  assert.equal(result.lawyer, '郑振');
  assert.equal(result.query, '泰基置业');
  assert.equal(result.city, undefined);
  assert.equal(result.province, undefined);
});

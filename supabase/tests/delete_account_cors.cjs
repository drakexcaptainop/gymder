const { readFileSync } = require('node:fs');
const { stripTypeScriptTypes } = require('node:module');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const source = stripTypeScriptTypes(readFileSync('supabase/functions/delete-account/index.ts', 'utf8'));
let handler;
const context = { Deno: { serve: fn => { handler = fn; }, env: { get: () => undefined } }, Request, Response, fetch };
vm.runInNewContext(source, context);
(async () => {
  for (const [method, headers, expected] of [
    ['OPTIONS', {}, 204], ['GET', {}, 405], ['POST', {}, 401],
    ['POST', { authorization: 'Bearer test-only' }, 500],
  ]) {
    const response = await handler(new Request('http://localhost/delete-account', { method, headers }));
    assert.equal(response.status, expected);
    assert.equal(response.headers.get('access-control-allow-origin'), '*');
    assert.match(response.headers.get('access-control-allow-headers'), /authorization/);
    assert.match(response.headers.get('access-control-allow-methods'), /OPTIONS/);
  }
  context.Deno.env.get = () => 'local-test-value';
  context.fetch = async (url) => {
    if (url.endsWith('/auth/v1/user')) return new Response(JSON.stringify({ id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' }), { status: 200 });
    if (url.endsWith('/rest/v1/rpc/my_account_storage_objects')) return new Response('[]', { status: 200 });
    if (url.includes('/auth/v1/admin/users/')) return new Response(null, { status: 204 });
    throw new Error('unexpected test request');
  };
  const success = await handler(new Request('http://localhost/delete-account', { method: 'POST', headers: { authorization: 'Bearer test-only' } }));
  assert.equal(success.status, 204);
  assert.equal(success.headers.get('access-control-allow-origin'), '*');
  context.fetch = async () => { throw new Error('offline test failure'); };
  const failed = await handler(new Request('http://localhost/delete-account', { method: 'POST', headers: { authorization: 'Bearer test-only' } }));
  assert.equal(failed.status, 500);
  assert.equal(failed.headers.get('access-control-allow-origin'), '*');
  console.log('Delete-account CORS checks passed.');
})().catch(error => { console.error(error); process.exitCode = 1; });

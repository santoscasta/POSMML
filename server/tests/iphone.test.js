import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { randomUUID } from 'node:crypto';
import { build } from 'esbuild';

const bundle = await build({
  stdin: { contents: `
    export * from './src/utils/auth.ts';
    export * from './src/utils/apiClient.ts';
    export * from './src/utils/print.ts';
    export * from './src/utils/scan.ts';
    export * from './src/utils/exportCSV.ts';
  `, resolveDir: process.cwd() },
  bundle: true, write: false, format: 'iife', globalName: 'pos',
  define: { 'import.meta.env': '{"VITE_API_URL":"/api"}' },
});

function iphone(postMessage) {
  const window = new EventTarget();
  window.location = { href: 'posmml://app/', pathname: '/' };
  const handlers = { posAPI: { postMessage } };
  window.webkit = { messageHandlers: handlers };
  const storage = new Map();
  class CustomEvent extends Event {}
  const context = vm.createContext({
    window, Headers, Response, URL, Blob, performance, crypto: { randomUUID }, CustomEvent,
    sessionStorage: { getItem: k => storage.get(k), setItem: (k,v) => storage.set(k,v), removeItem: k => storage.delete(k) },
    document: { visibilityState: 'visible', querySelector: () => null }, navigator: { onLine: true },
    setTimeout, clearTimeout,
  });
  vm.runInContext(bundle.outputFiles[0].text, context);
  return { pos: context.pos, storage, handlers };
}

const response = (data, status = 200) => ({ status, body: JSON.stringify(data), headers: { 'X-Request-ID': 'received' } });

test('iPhone keeps the token in memory, forwards one mutation, and respects 401', async () => {
  const calls = [];
  const { pos, storage } = iphone(async request => {
    calls.push(request);
    if (request.path === '/api/checkout') return response({ error: 'Pendiente', code: 'PENDING' }, 409);
    return response({ error: 'Sin sesión' }, 401);
  });
  pos.setSessionToken('test-token');
  assert.equal(storage.has('pos.access-session.v1'), false);
  await assert.rejects(pos.apiPost('/checkout', { operationId: 'original' }), { code: 'PENDING', requestId: 'received' });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].method, 'POST');
  assert.equal(calls[0].headers.authorization, 'Bearer test-token');
  assert.equal(JSON.parse(calls[0].text).operationId, 'original');
  assert.equal(pos.hasCredentials(), true);
  await assert.rejects(pos.apiGet('/auth/me'), /Sin sesión/);
  assert.equal(pos.hasCredentials(), false);
});

test('scanning matches exact active variants across pages and reports ambiguous codes', async () => {
  const active = { status: 'ACTIVE', id: 'p' };
  const { pos } = iphone(async request => {
    const after = JSON.parse(request.text).variables.after;
    const nodes = after
      ? [{ id: 'exact', barcode: '0123', product: active }]
      : [{ id: 'partial', barcode: '01234', product: active }, { id: 'draft', sku: '0123', product: { status: 'DRAFT' } }];
    return response({ data: { productVariants: { edges: nodes.map(node => ({ node })),
      pageInfo: { hasNextPage: !after, endCursor: 'page-2' } } } });
  });
  const result = await pos.findBarcodeMatches('0123', []);
  assert.equal(result.length, 1);
  assert.equal(result[0].variant.id, 'exact');
  const variants = [{ id: 'a', barcode: '0123' }, { id: 'b', sku: '0123' }];
  assert.equal((await pos.findBarcodeMatches('0123', [{ ...active, variants }])).length, 2);
});

test('iPhone sends the ticket and CSV to native handlers without opening browser windows', async () => {
  const { pos, handlers } = iphone();
  const ticket = '<html><body>Venta</body></html>';
  handlers.posPrint = { postMessage: async html => html === ticket };
  assert.equal(await pos.printDocument(ticket), true);
  handlers.posPrint.postMessage = async () => { throw new Error('Cancelado'); };
  assert.equal(await pos.printDocument(ticket), false);
  assert.match(pos.printFailure(), /AirPrint/);
  let exported;
  handlers.posCSV = { postMessage: async input => { exported = input; return true; } };
  pos.exportCSV('jornadas.csv', 'día;horas');
  assert.equal(exported.name, 'jornadas.csv');
  assert.equal(exported.text, 'día;horas');
});

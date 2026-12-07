import assert from 'node:assert/strict';
import { generateKeyPairSync, verify as verifySignature } from 'node:crypto';
import verifyPro, { hasTestEntitlement } from './netlify/functions/verify-pro.mjs';

const active = {
  testPurchaseContext: { fopType: 'TEST' },
  purchaseStateContext: { purchaseState: 'PURCHASED' },
  acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
  productLineItem: [{ productId: 'membership_hub_pro_test', productOfferDetails: {
    consumptionState: 'CONSUMPTION_STATE_YET_TO_BE_CONSUMED', refundableQuantity: 1,
  } }],
};
assert.equal(hasTestEntitlement(active), true);
for (const change of [
  { testPurchaseContext: undefined },
  { purchaseStateContext: { purchaseState: 'PENDING' } },
  { purchaseStateContext: { purchaseState: 'CANCELLED' } },
  { acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING' },
  { productLineItem: [{ ...active.productLineItem[0], productId: 'another_item' }] },
  ...[{ refundableQuantity: 0 }, { refundableQuantity: '1' }, { consumptionState: 'CONSUMPTION_STATE_CONSUMED' }, { rentOfferDetails: {} }].map(info =>
    ({ productLineItem: [{ ...active.productLineItem[0], productOfferDetails: { ...active.productLineItem[0].productOfferDetails, ...info } }] }))
]) assert.equal(hasTestEntitlement({ ...active, ...change }), false);

const setting = 'PLAY_SANDBOX_SERVICE_ACCOUNT';
const originalSetting = process.env[setting];
const originalFetch = globalThis.fetch;
const url = 'https://membership-hub.test/api/verify-pro';
const token = 'sample/test+token=';
const oauthUrl = 'https://oauth2.googleapis.com/token';
const publisherUrl = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' +
  'com.hey966.membership_hub/purchases/productsv2/tokens/' + encodeURIComponent(token);
const post = body => new Request(url, { method: 'POST', body });

try {
  globalThis.fetch = async () => assert.fail('unexpected outbound request');
  delete process.env[setting];
  assert.equal((await verifyPro(new Request(url))).status, 405);
  assert.equal((await verifyPro(post(JSON.stringify({ token })))).status, 503);

  const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  process.env[setting] = JSON.stringify({
    client_email: 'fixture@example.invalid',
    private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
  });
  for (const body of ['{', '{"token":[]}', '{"token":"bad value"}']) {
    assert.equal((await verifyPro(post(body))).status, 400);
  }
  assert.equal((await verifyPro(post('x'.repeat(8193)))).status, 413);

  for (const [upstream, purchase, expected, owned] of [
    [200, active, 200, true],
    [200, { ...active, testPurchaseContext: undefined }, 200, false],
    [200, { ...active, purchaseStateContext: { purchaseState: 'CANCELLED' } }, 200, false],
    [404, {}, 200, false],
    [410, {}, 200, false],
    [403, {}, 503, undefined],
    [429, {}, 503, undefined],
  ]) {
    const calls = [];
    globalThis.fetch = async (endpoint, options) => {
      calls.push(endpoint);
      assert.equal(options.redirect, 'error');
      if (endpoint === oauthUrl) {
        assert.equal(options.method, 'POST');
        assert.equal(options.body.get('grant_type'), 'urn:ietf:params:oauth:grant-type:jwt-bearer');
        const [header, payload, signature] = options.body.get('assertion').split('.');
        const claims = JSON.parse(Buffer.from(payload, 'base64url'));
        assert.equal(claims.iss, 'fixture@example.invalid');
        assert.equal(claims.aud, oauthUrl);
        assert.equal(claims.scope, 'https://www.googleapis.com/auth/androidpublisher');
        assert.equal(claims.exp - claims.iat, 300);
        assert(verifySignature('RSA-SHA256', Buffer.from(header + '.' + payload),
          publicKey, Buffer.from(signature, 'base64url')));
        return Response.json({ access_token: 'ephemeral-test-access' });
      }
      assert.equal(endpoint, publisherUrl);
      assert.equal(options.headers.Authorization, 'Bearer ephemeral-test-access');
      return Response.json(purchase, { status: upstream });
    };
    const reply = await verifyPro(post(JSON.stringify({ token })));
    assert.deepEqual(calls, [oauthUrl, publisherUrl]);
    assert.equal(reply.status, expected);
    assert.equal(reply.headers.get('Cache-Control'), 'no-store');
    assert.deepEqual(await reply.json(), owned === undefined ? {} : { owned });
  }

  const calls = [];
  globalThis.fetch = async endpoint => {
    calls.push(endpoint);
    return Response.json({}, { status: 401 });
  };
  assert.equal((await verifyPro(post(JSON.stringify({ token })))).status, 503);
  assert.deepEqual(calls, [oauthUrl]);
} finally {
  globalThis.fetch = originalFetch;
  if (originalSetting === undefined) delete process.env[setting];
  else process.env[setting] = originalSetting;
}

console.log('Pro verification checks passed');

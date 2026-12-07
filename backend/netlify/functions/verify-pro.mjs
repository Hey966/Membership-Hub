import { createSign } from 'node:crypto';

const packageName = 'com.hey966.membership_hub';
const product = 'membership_hub_pro_test';
const oauthUrl = 'https://oauth2.googleapis.com/token';

export function hasTestEntitlement(purchase) {
  return purchase?.testPurchaseContext?.fopType === 'TEST' &&
    purchase.purchaseStateContext?.purchaseState === 'PURCHASED' &&
    purchase.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED' &&
    Array.isArray(purchase.productLineItem) &&
    purchase.productLineItem.some(item => item?.productId === product &&
      item.productOfferDetails?.consumptionState === 'CONSUMPTION_STATE_YET_TO_BE_CONSUMED' &&
      Number.isInteger(item.productOfferDetails.refundableQuantity) &&
      item.productOfferDetails.refundableQuantity > 0 &&
      !item.productOfferDetails.rentOfferDetails);
}

async function getAccessToken(credentials) {
  const now = Math.floor(Date.now() / 1000);
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  const claims = [
    encode({ alg: 'RS256', typ: 'JWT' }),
    encode({ iss: credentials.client_email, aud: oauthUrl, iat: now, exp: now + 300,
      scope: 'https://www.googleapis.com/auth/androidpublisher' }),
  ].join('.');
  const signature = createSign('RSA-SHA256').update(claims).sign(credentials.private_key, 'base64url');
  const res = await fetch(oauthUrl, {
    method: 'POST', redirect: 'error', signal: AbortSignal.timeout(5000),
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: claims + '.' + signature }),
  });
  if (!res.ok) throw new Error('authorization');
  const access = (await res.json()).access_token;
  if (typeof access !== 'string' || !access) throw new Error('authorization');
  return access;
}

export default async function verify(request) {
  const reply = (status, value) => Response.json(value, { status, headers: { 'Cache-Control': 'no-store' } });
  if (request.method !== 'POST') return reply(405, {});
  const config = process.env.PLAY_SANDBOX_SERVICE_ACCOUNT;
  if (!config) return reply(503, {});
  let token;
  try {
    const body = request.body?.getReader();
    if (!body) return reply(400, {});
    const parts = [];
    let length = 0;
    while (true) {
      const { done, value } = await body.read();
      if (done) break;
      length += value.length;
      if (length > 8192) { await body.cancel(); return reply(413, {}); }
      parts.push(value);
    }
    token = JSON.parse(Buffer.concat(parts).toString('utf8')).token;
    if (typeof token !== 'string' || !/^[A-Za-z0-9._~+=/-]{1,4096}$/.test(token)) return reply(400, {});
  } catch { return reply(400, {}); }
  try {
    const access = await getAccessToken(JSON.parse(config));
    const endpoint = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' +
      packageName + '/purchases/productsv2/tokens/' + encodeURIComponent(token);
    const res = await fetch(endpoint, { redirect: 'error', signal: AbortSignal.timeout(5000),
      headers: { Authorization: 'Bearer ' + access } });
    if ([404, 410].includes(res.status)) return reply(200, { owned: false });
    if (!res.ok) return reply(503, {});
    return reply(200, { owned: hasTestEntitlement(await res.json()) });
  } catch { return reply(503, {}); }
}

export const config = { path: '/api/verify-pro' };

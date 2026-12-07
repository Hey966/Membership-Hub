import assert from 'node:assert/strict';
import { hasTestEntitlement } from './netlify/functions/verify-pro.mjs';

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
  ...[{ refundableQuantity: 0 }, { consumptionState: 'CONSUMPTION_STATE_CONSUMED' }, { rentOfferDetails: {} }].map(info =>
    ({ productLineItem: [{ ...active.productLineItem[0], productOfferDetails: { ...active.productLineItem[0].productOfferDetails, ...info } }] }))
]) assert.equal(hasTestEntitlement({ ...active, ...change }), false);

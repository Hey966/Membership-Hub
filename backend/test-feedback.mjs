import assert from 'node:assert/strict';
import {validate} from './netlify/functions/feedback.mjs';
const good={category:'會員跳轉錯誤',merchant:'測試',description:'測試會員卡無法正常跳轉的問題',version:'1.2.0',platform:'android'};
assert.equal(validate(good),true);
assert.equal(validate({...good,description:'短'}),false);
assert.equal(validate({...good,description:'a'.repeat(2001)}),false);
assert.equal(validate({...good,token:'bad'}),false);
assert.equal(validate({...good,platform:'other'}),false);
console.log('feedback validation passed');

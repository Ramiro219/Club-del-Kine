import assert from 'node:assert/strict'
import test from 'node:test'
import { integerRange, optionalEmail, requiredText } from '../src/utils/configurationValidation.ts'
import { calculateCashNet } from '../src/utils/cashMath.ts'

test('normaliza textos y emails válidos', () => {
  assert.equal(requiredText(' Centro ', 'Nombre'), 'Centro')
  assert.equal(optionalEmail(' INFO@CENTRO.COM '), 'info@centro.com')
  assert.equal(integerRange(24, 'Horas', 1, 168), 24)
})

test('rechaza valores inválidos', () => {
  assert.throws(() => requiredText('  ', 'Nombre'), /obligatorio/)
  assert.throws(() => optionalEmail('sin-arroba'), /email válido/)
  assert.throws(() => integerRange(0, 'Horas', 1, 168), /entre 1 y 168/)
})

test('calcula el saldo de caja descontando devoluciones y gastos',()=>{
  assert.equal(calculateCashNet(150000,10000,25000),115000)
  assert.equal(calculateCashNet(100.10,0.05,0.05),100)
  assert.throws(()=>calculateCashNet(100,-1,0),/números positivos/)
})

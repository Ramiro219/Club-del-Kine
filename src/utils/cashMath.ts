export function calculateCashNet(income:number,refunds:number,expenses:number){
  if([income,refunds,expenses].some((value)=>!Number.isFinite(value)||value<0))throw new Error('Los totales de caja deben ser números positivos.')
  return Math.round((income-refunds-expenses)*100)/100
}

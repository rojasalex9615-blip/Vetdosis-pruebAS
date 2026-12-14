const buttons = [...document.querySelectorAll('button[data-action]')];
const element = (id) => document.getElementById(id);
const messages = {
  paid: 'Confirmada. Se registró un solo abono de prueba.',
  review: 'Se envió a revisión. No se registró un abono adicional.',
  duplicate_delivery: 'Confirmación repetida. No se duplicó el abono.',
};
let state;
function render() {
  const { saleId, amountCents, status, paymentCount, reviewCount, qrText } = state;
  const value = new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' })
    .format(amountCents / 100);
  element('total').textContent = `${saleId} · ${value} MXN`;
  element('status').textContent = { pending: 'Pendiente', paid: 'Pagada', reversed: 'Revertida' }[status];
  element('payments').textContent = paymentCount;
  element('reviews').textContent = reviewCount;
  element('qr').hidden = !qrText;
  for (const button of buttons) {
    button.disabled = {
      qr: !!qrText || status !== 'pending',
      'wrong-amount': !qrText || status !== 'pending',
      confirm: !qrText || status !== 'pending',
      replay: !paymentCount,
      'second-transfer': !paymentCount,
    }[button.dataset.action];
  }
}
async function request(path, method = 'GET') {
  const response = await fetch(path, { method, headers: { 'x-vetdosis-qa': 'fixture' } });
  if (!response.ok) throw new Error('qa_failed');
  state = await response.json();
}
for (const button of buttons) {
  button.addEventListener('click', async () => {
    for (const control of buttons) control.disabled = true;
    try {
      await request('/qa/' + button.dataset.action, 'POST');
      element('outcome').textContent = messages[state.verdict] ?? 'QR listo. La venta sigue pendiente.';
    } catch {
      element('outcome').textContent = 'No se pudo completar el escenario.';
    } finally {
      render();
    }
  });
}
try {
  await request('/qa/sale');
  render();
} catch {
  element('status').textContent = 'Simulador no disponible';
}

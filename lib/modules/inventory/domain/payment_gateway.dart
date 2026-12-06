class SandboxPaymentResult {
  const SandboxPaymentResult(this.operationId, this.status);
  final String operationId;
  final String status;
}

abstract interface class PaymentGateway {
  Future<SandboxPaymentResult> authorize({
    required String operationId,
    required int amountCents,
    required Future<bool> Function() confirm,
  });
}

class SandboxPaymentGateway implements PaymentGateway {
  final Map<String, SandboxPaymentResult> _results = {};

  @override
  Future<SandboxPaymentResult> authorize({
    required String operationId,
    required int amountCents,
    required Future<bool> Function() confirm,
  }) async {
    if (operationId.trim().isEmpty ||
        amountCents <= 0 ||
        amountCents > 100000000000) {
      throw const FormatException('Solicitud de sandbox inválida.');
    }
    final previous = _results[operationId];
    if (previous != null) return previous;
    final result = SandboxPaymentResult(
      operationId,
      await confirm() ? 'sandbox_approved' : 'cancelled',
    );
    _results[operationId] = result;
    return result;
  }
}

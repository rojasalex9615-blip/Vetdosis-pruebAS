abstract interface class SubscriptionRepository {
  Future<Map<String, dynamic>> dashboard(String clinic);
  Future<String> checkout(String request);
  Future<void> redeem(String clinic, String operation);
  Future<void> request(
    String clinic,
    String plan,
    String period,
    String operation,
  );
}

abstract interface class PaymentHistoryRepository {
  Future<List<Map<String, dynamic>>> paymentHistory(String clinic);
}

abstract interface class LaunchTrialRepository {
  Future<Map<String, dynamic>> startTrial(String clinic, String plan);
}

abstract interface class PaidCheckoutRepository {
  Future<String> checkoutConfirmed({
    required String request,
    required String plan,
    required String period,
    required int amountCents,
    required String offerType,
  });
}

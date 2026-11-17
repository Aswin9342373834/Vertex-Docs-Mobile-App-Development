import 'package:flutter/material.dart';
import '../data/payment_api_service.dart';
import '../models/payment_model.dart';

class PaymentProvider extends ChangeNotifier {
  bool _isLoading = false;
  PaymentStatus _status = PaymentStatus.initial;
  String? _errorMessage;
  PaymentOrderModel? _currentOrder;
  PaymentTransactionModel? _lastVerifiedPayment;
  List<PaymentTransactionModel> _history = [];

  bool get isLoading => _isLoading;
  PaymentStatus get status => _status;
  String? get errorMessage => _errorMessage;
  PaymentOrderModel? get currentOrder => _currentOrder;
  PaymentTransactionModel? get lastVerifiedPayment => _lastVerifiedPayment;
  List<PaymentTransactionModel> get history => _history;

  bool get isOrderCreating => _status == PaymentStatus.orderCreating;
  bool get isProcessingCheckout => _status == PaymentStatus.processingCheckout;
  bool get isVerifying => _status == PaymentStatus.verifying;
  bool get isSuccess => _status == PaymentStatus.success;
  bool get isFailed => _status == PaymentStatus.failed;
  bool get isCancelled => _status == PaymentStatus.cancelled;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void setError(String message) {
    _errorMessage = message;
    _status = PaymentStatus.failed;
    _isLoading = false;
    notifyListeners();
  }

  void setProcessingCheckout() {
    _status = PaymentStatus.processingCheckout;
    _errorMessage = null;
    notifyListeners();
  }

  void setPaymentCancelled([String message = 'Payment cancelled by user. You can retry whenever you are ready.']) {
    _status = PaymentStatus.cancelled;
    _isLoading = false;
    _errorMessage = message;
    notifyListeners();
  }

  /// Initiates order creation on the backend.
  /// Prevents duplicate simultaneous requests.
  Future<PaymentOrderModel?> initiateOrder(String planId) async {
    if (_isLoading) {
      debugPrint('[PaymentProvider] Order creation already in progress. Ignoring duplicate call.');
      return _currentOrder;
    }

    _isLoading = true;
    _status = PaymentStatus.orderCreating;
    _errorMessage = null;
    notifyListeners();

    try {
      final order = await PaymentApiService.createOrder(planId: planId);
      _currentOrder = order;
      _status = PaymentStatus.orderCreated;
      _isLoading = false;
      notifyListeners();
      return order;
    } catch (e) {
      _isLoading = false;
      _status = PaymentStatus.failed;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  /// Verifies payment on the backend.
  /// NEVER marks payment successful based only on Flutter callbacks.
  Future<PaymentVerificationResultModel?> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
    bool sandboxVerification = false,
  }) async {
    if (_isLoading && _status == PaymentStatus.verifying) {
      debugPrint('[PaymentProvider] Payment verification already in progress. Ignoring duplicate call.');
      return null;
    }

    _isLoading = true;
    _status = PaymentStatus.verifying;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await PaymentApiService.verifyPayment(
        orderId: orderId,
        paymentId: paymentId,
        signature: signature,
        sandboxVerification: sandboxVerification,
      );

      if (result.success && result.payment != null) {
        _lastVerifiedPayment = result.payment;
        _status = PaymentStatus.success;
      } else {
        _status = PaymentStatus.failed;
        _errorMessage = result.message.isNotEmpty
            ? result.message
            : 'Payment verification failed on the server.';
      }

      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      _status = PaymentStatus.failed;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  /// Loads payment transaction history for the authenticated user.
  Future<void> fetchHistory() async {
    _isLoading = true;
    notifyListeners();

    try {
      final items = await PaymentApiService.getHistory();
      _history = items;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  /// Fetches single payment detail for receipt view.
  Future<PaymentTransactionModel?> fetchPaymentById(String id) async {
    try {
      return await PaymentApiService.getPaymentById(id);
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  void resetOrder() {
    _currentOrder = null;
    _lastVerifiedPayment = null;
    _errorMessage = null;
    _status = PaymentStatus.initial;
    _isLoading = false;
    notifyListeners();
  }

  void reset() => resetOrder();
}

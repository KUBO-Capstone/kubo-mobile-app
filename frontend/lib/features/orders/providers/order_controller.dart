import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/data/order_service.dart';
import '../../login/services/auth_service.dart';
import '../../shell/providers/app_shell_controller.dart';

/// One order's detail page: the record plus the ship / deliver / cancel
/// actions, whichever the signed-in user's side and the status allow.
class OrderController extends ChangeNotifier {
  OrderController({required this.orderId, OrderService? service})
      : _service = service ?? OrderService();

  final int orderId;
  final OrderService _service;

  OrderRecord? order;
  bool isLoading = true;

  /// True while a ship / deliver / cancel request is in flight.
  bool isBusy = false;
  String? errorMessage;

  /// Whether anything changed since the page opened, so the caller knows
  /// to reload its own list or thread when this page pops.
  bool changed = false;

  int? get userId => AuthService.currentUserId;

  Future<void> load() async {
    final id = userId;
    if (id == null) {
      errorMessage = tr('Log in to view orders.');
      isLoading = false;
      notifyListeners();
      return;
    }
    isLoading = true;
    notifyListeners();
    try {
      order = await _service.fetchOrder(orderId: orderId);
      errorMessage = null;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Stores the seller's handover photos and returns their server paths for
  /// [respond]'s `photos`. Throws when the upload fails.
  Future<List<String>> uploadHandoverPhotos(List<File> files) =>
      _service.uploadHandoverPhotos(orderId: orderId, files: files);

  /// Returns an error string to show, or null on success.
  Future<String?> respond(OrderAction action, {String? courierName, String? trackingNumber, List<String>? photos}) async {
    final id = userId;
    if (id == null) return tr('Log in to update orders.');
    isBusy = true;
    notifyListeners();
    try {
      order = await _service.respond(
        orderId: orderId,
        action: action,
        courierName: courierName,
        trackingNumber: trackingNumber,
        photos: photos,
      );
      changed = true;
      // A cancelled order puts its quantity back on the listing.
      if (action == OrderAction.cancel) AppShellController.instance.notifyListingsChanged();
      return null;
    } catch (error) {
      return error.toString().replaceFirst('Exception: ', '');
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}

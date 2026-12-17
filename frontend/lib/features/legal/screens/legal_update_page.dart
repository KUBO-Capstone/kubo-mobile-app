import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import '../../login/services/auth_service.dart';
import '../../login/widgets/log_out_flow.dart';
import '../../orders/providers/orders_controller.dart';
import '../../orders/screens/order_page.dart';
import '../../orders/widgets/order_card.dart';
import '../../profile/widgets/delete_account_flow.dart';
import '../services/legal_service.dart';
import '../widgets/legal_agreement.dart';

/// Shown in place of the app when the signed-in account has not accepted
/// the current Terms of Service and Privacy Policy: accounts from before
/// they existed, and everyone after they change in a way that matters
/// (the server's `needs_legal_acceptance`). The only ways on are to accept
/// or to log out. Orders already in progress stay reachable, so nobody has
/// to accept to finish (or cancel) a deal, or to clear the way to deleting
/// their account.
class LegalUpdatePage extends StatefulWidget {
  const LegalUpdatePage({super.key, this.service});

  /// Tests pass a fake; otherwise one is made and closed with the page.
  final LegalService? service;

  @override
  State<LegalUpdatePage> createState() => _LegalUpdatePageState();
}

class _LegalUpdatePageState extends State<LegalUpdatePage> {
  late final LegalService _service = widget.service ?? LegalService();

  /// The version current when the page opened: what the user is agreeing
  /// to. Fetched again only when the server says it changed.
  late Future<String> _version;
  bool _agreed = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _version = _loadVersion();
  }

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<String> _loadVersion() => _service.currentVersion()..ignore();

  Future<void> _accept() async {
    if (!_agreed) {
      setState(() => _error = tr('Tick the box to continue, or log out.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      String version;
      try {
        version = await _version;
      } catch (_) {
        // Offline when the page opened: nothing newer can have been shown.
        _version = _loadVersion();
        version = await _version;
      }
      await _service.accept(version);
      // The shell is listening, and shows the app instead of this page.
      AuthService.markLegalAccepted();
    } on LegalVersionChangedException catch (error) {
      if (mounted) {
        setState(() {
          _agreed = false;
          _error = error.message;
          _version = _loadVersion();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        // Centred top to bottom on a tall screen, so it doesn't sit in the top
        // half with empty space below; scrolls when it doesn't fit.
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.verified_user_outlined, color: AppColors.green, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      tr('Our Terms and Privacy Policy'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.black),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr('Before you continue, please read and accept Kubo\'s Terms of Service and Privacy Policy. ' 'They explain the rules for buying and selling on Kubo, what information we collect, ' 'who can see it, and the rights you have over it.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.gray, fontSize: 14, height: 1.45),
                    ),
                    const SizedBox(height: 20),
                    LegalAgreementCheckbox(
                      value: _agreed,
                      errorText: _error,
                      onChanged: (value) => setState(() {
                        _agreed = value;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      key: const Key('legal-update-accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: AppColors.white,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _saving ? null : _accept,
                      child: _saving
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
                          : Text(tr('Accept and Continue'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('legal-update-orders'),
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _OrdersInProgressPage())),
                      child: Text(tr('Finish Orders in Progress'), style: TextStyle(color: AppColors.green)),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => endSessionAndShowLogin(Navigator.of(context, rootNavigator: true)),
                      child: Text(tr('Log Out'), style: TextStyle(color: AppColors.gray)),
                    ),
                    // Erasure is a right of its own (Data Privacy Act): nobody has
                    // to accept new terms to be able to leave.
                    TextButton(
                      key: const Key('legal-update-delete'),
                      onPressed: _saving ? null : () => confirmAndDeleteAccount(context),
                      child: Text(tr('Delete My Account Instead'), style: TextStyle(color: Colors.red.shade700)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The orders still to be handed over or received, reachable from the Terms
/// screen without accepting: each opens its order page, to finish it.
class _OrdersInProgressPage extends StatefulWidget {
  const _OrdersInProgressPage();

  @override
  State<_OrdersInProgressPage> createState() => _OrdersInProgressPageState();
}

class _OrdersInProgressPageState extends State<_OrdersInProgressPage> {
  final OrdersController _orders = OrdersController();

  @override
  void initState() {
    super.initState();
    _orders.load();
  }

  @override
  void dispose() {
    _orders.dispose();
    super.dispose();
  }

  // Without the link to the chat: the order page itself hands over, confirms,
  // cancels and reviews, while the chat is where offers, counters and other
  // listings start new deals, which wait until the terms are accepted.
  Future<void> _open(int orderId) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrderPage(orderId: orderId, openChat: false)));
    if (mounted) _orders.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: KuboPageAppBar(title: tr('Orders in Progress')),
      body: ListenableBuilder(
        listenable: _orders,
        builder: (context, _) {
          final open = _orders.orders.where((order) => order.status.isOpen).toList();
          final userId = _orders.userId;
          if (_orders.isLoading && open.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_orders.errorMessage != null && open.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_orders.errorMessage!, textAlign: TextAlign.center),
                    TextButton(onPressed: _orders.load, child: Text(tr('Try Again'))),
                  ],
                ),
              ),
            );
          }
          if (open.isEmpty || userId == null) {
            return Center(child: Text(tr('You have no orders in progress.')));
          }
          return RefreshIndicator(
            onRefresh: _orders.load,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: open.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) =>
                  OrderCard(order: open[index], userId: userId, onTap: () => _open(open[index].id)),
            ),
          );
        },
      ),
    );
  }
}

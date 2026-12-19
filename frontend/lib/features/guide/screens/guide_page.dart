import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/app_preferences.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/language_picker.dart';
import '../../login/services/auth_service.dart';

/// How Kubo works, in a few short pages for someone selling and someone
/// buying. Shown once to each account after it signs in on this device, and
/// again any time from the Explore menu and Account Settings.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  static Route<void> route() => MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const GuidePage());

  /// Opens the guide if the signed-in account has not seen it on this
  /// device, and waits until it is closed.
  static Future<void> showOnce(NavigatorState navigator) async {
    final userId = AuthService.currentUserId;
    if (userId == null) return;
    final key = AppPreferences.guideSeen(userId);
    if (!await AppPreferences.instance.isUnset(key)) return;
    if (!navigator.mounted || AuthService.currentUserId != userId) return;
    // Seen as soon as it opens, so closing the app on it is enough to skip it.
    await AppPreferences.instance.write(key, 'yes');
    if (navigator.mounted) await navigator.push(route());
  }

  @override
  State<GuidePage> createState() => _GuidePageState();
}

/// One page: what to do and where. The texts go through [tr] when shown.
class _Step {
  const _Step(this.icon, this.title, this.text);

  final IconData icon;
  final String title;
  final String text;
}

const _selling = <_Step>[
  _Step(
    Icons.add_photo_alternate_outlined,
    'List your harvest',
    'Tap the + at the bottom of the screen. Add clear photos, your price and how much you have. Your profile needs a contact number and address first.',
  ),
  _Step(
    Icons.show_chart,
    'Check the market price',
    'The Market tab shows the average price of each crop in the country and in your region, so you know what to ask.',
  ),
  _Step(
    Icons.local_offer_outlined,
    'Answer offers',
    'Buyers send you their price and quantity in the chat. Accept, decline, or counter with your own price.',
  ),
  _Step(
    Icons.local_shipping_outlined,
    'Hand it over',
    'Drop the produce off at the bagsakan center, or give it to the courier you agreed on. Then mark it on the order. The buyer pays you directly.',
  ),
];

const _buying = <_Step>[
  _Step(
    Icons.search,
    'Find fresh produce',
    'Browse Home, or search for a crop, a town or a seller. Map View shows what is near you.',
  ),
  _Step(
    Icons.local_offer_outlined,
    'Make an offer',
    'Open a listing and tap Make Offer. Set your price, how much you want, and pickup or delivery.',
  ),
  _Step(
    Icons.chat_bubble_outline,
    'Talk to the farmer',
    'Ask about the produce in the chat. The farmer can accept your offer or send one back.',
  ),
  _Step(
    Icons.inventory_2_outlined,
    'Get your order',
    'Pay the farmer directly at handover. Once you have the produce, tap Order Received, then leave a review.',
  ),
];

class _GuidePageState extends State<GuidePage> {
  PageController _pages = PageController();

  /// The pages being read; null on the first page, which asks.
  List<_Step>? _steps;
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  // A fresh controller each time, so a guide always starts on its first page.
  void _read(List<_Step>? steps) {
    final old = _pages;
    setState(() {
      _pages = PageController();
      _steps = steps;
      _page = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _turnTo(int page) {
    _pages.animateToPage(page, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  // To the page before; from the first one, to the choice.
  void _back() => _page > 0 ? _turnTo(_page - 1) : _read(null);

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return PopScope(
      canPop: steps == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Goes back a step; from the first page, closes the guide.
                    const KuboBackButton(),
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Skip'))),
                  ],
                ),
              ),
              Expanded(child: steps == null ? _choice() : _reader(steps)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Text(
          tr('Welcome to Kubo'),
          style: const TextStyle(color: AppColors.black, fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          tr('Farmers and buyers deal directly here. See how it works in four short steps.'),
          style: const TextStyle(color: AppColors.gray, fontSize: 15, height: 1.45),
        ),
        const SizedBox(height: 24),
        _ChoiceCard(
          icon: Icons.agriculture_outlined,
          title: tr('I want to sell'),
          text: tr('For farmers and growers'),
          onTap: () => _read(_selling),
        ),
        const SizedBox(height: 12),
        _ChoiceCard(
          icon: Icons.shopping_basket_outlined,
          title: tr('I want to buy'),
          text: tr('For homes, stores and restaurants'),
          onTap: () => _read(_buying),
        ),
        const SizedBox(height: 28),
        Text(
          tr('Language'),
          style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const LanguageChoices(),
      ],
    );
  }

  Widget _reader(List<_Step> steps) {
    final isLast = _page == steps.length - 1;
    final selling = identical(steps, _selling);
    return Column(
      children: [
        Expanded(
          child: PageView(
            key: ValueKey(_pages),
            controller: _pages,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              for (var i = 0; i < steps.length; i++) _StepView(step: steps[i], number: i + 1, count: steps.length),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50, minWidth: double.infinity),
                child: FilledButton(
                  onPressed: isLast ? () => Navigator.of(context).pop() : () => _turnTo(_page + 1),
                  child: Text(isLast ? tr('Start Using Kubo') : tr('Next'), textAlign: TextAlign.center),
                ),
              ),
              TextButton(
                onPressed: isLast ? () => _read(selling ? _buying : _selling) : _back,
                child: Text(
                  !isLast
                      ? tr('Back')
                      : selling
                      ? tr('See how buying works')
                      : tr('See how selling works'),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepView extends StatelessWidget {
  const _StepView({required this.step, required this.number, required this.count});

  final _Step step;
  final int number;
  final int count;

  @override
  Widget build(BuildContext context) {
    // Centred when it fits, scrolls when it does not.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            children: [
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(color: AppColors.green.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: Icon(step.icon, size: 52, color: AppColors.green),
              ),
              const SizedBox(height: 24),
              Text(
                tr('Step {number} of {count}', {'number': number, 'count': count}),
                style: const TextStyle(color: AppColors.green, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                tr(step.title),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.black, fontSize: 24, fontWeight: FontWeight.w800, height: 1.2),
              ),
              const SizedBox(height: 12),
              Text(
                tr(step.text),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.black, fontSize: 16, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({required this.icon, required this.title, required this.text, required this.onTap});

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.softBackground,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, size: 34, color: AppColors.green),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: AppColors.black, fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(text, style: const TextStyle(color: AppColors.gray, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import 'get_started_page.dart';
import '../widgets/kubo_hero_image.dart';

/// Intermediate onboarding page that leads into the detailed profile form.
class CreateAccountPage extends StatelessWidget {
  const CreateAccountPage({super.key});

  /// Route name used when the app pushes the create-account introduction.
  static const routeName = '/create-account';

  @override
  // Builds the account-creation landing page and its navigation controls.
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Column(
                      children: [
                        const KuboHeroImage(),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: Column(
                            children: [
                              const Text(
                                'KUBO',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                tr('First time here?\nWe\'ll help you get started'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.black,
                                  fontSize: 14,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 28),
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.green,
                                    foregroundColor: AppColors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const GetStartedPage(),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    tr('Create Account'),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                tr('Already have an account?'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.gray,
                                  fontSize: 12,
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                },
                                child: Text(
                                  tr('Back to Login'),
                                  style: TextStyle(
                                    color: AppColors.green,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            // Back to the login screen, top left as on every other screen; on a
            // white disc so it reads over the photo.
            Positioned(
              top: 4,
              left: 4,
              child: Material(
                color: AppColors.white.withValues(alpha: 0.9),
                shape: const CircleBorder(),
                child: const KuboBackButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

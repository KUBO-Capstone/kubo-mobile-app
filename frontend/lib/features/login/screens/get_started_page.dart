import 'package:flutter/material.dart';
import 'package:philippines_rpcmb/philippines_rpcmb.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/name_format.dart';
import '../../../core/utils/password_policy.dart';
import '../../../core/utils/ph_mobile_number.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/kubo_password_checklist.dart';
import '../../../shared/widgets/kubo_password_field.dart';
import '../../legal/widgets/legal_agreement.dart';
import '../../shell/screens/app_shell.dart';
import '../providers/get_started_form_controller.dart';
import '../services/auth_service.dart';
import '../widgets/login_field_section.dart';
import 'verify_email_page.dart';

/// Profile setup form that collects the user's basic onboarding details.
class GetStartedPage extends StatefulWidget {
  const GetStartedPage({super.key});

  /// Route name used for the onboarding profile-setup screen.
  static const routeName = '/get-started';

  @override
  // Creates the state object that owns the form controller and text controller.
  State<GetStartedPage> createState() => _GetStartedPageState();
}

/// State holder for the multi-field onboarding form.
class _GetStartedPageState extends State<GetStartedPage> {
  /// Controller that stores the onboarding selections and derived city list.
  late final GetStartedFormController _controller;

  /// Text controller bound to the username input field.
  late final TextEditingController _usernameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmPasswordController;
  late final TextEditingController _contactNumberController;
  late final TextEditingController _zipCodeController;
  final _authService = AuthService();
  bool _isSubmitting = false;

  /// Set by Create Account: from then on the password rules not met yet
  /// show in red, and a confirmation that differs or an incomplete contact
  /// number says so.
  bool _submitted = false;

  /// The "I agree to the Terms of Service and Privacy Policy" box. Starts
  /// unticked; Create Account says so if it still is.
  bool _acceptedTerms = false;
  final _passwordKey = GlobalKey();
  final _contactNumberKey = GlobalKey();

  @override
  // Initializes controllers for the form fields and reactive state updates.
  void initState() {
    super.initState();
    _controller = GetStartedFormController();
    _usernameController = TextEditingController();
    _lastNameController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
    _contactNumberController = TextEditingController();
    _zipCodeController = TextEditingController();
  }

  @override
  // Releases both controllers when the page is removed from the tree.
  void dispose() {
    _usernameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _contactNumberController.dispose();
    _zipCodeController.dispose();
    _authService.dispose();
    _controller.dispose();
    super.dispose();
  }

  // Builds the filled input decoration used by dropdowns and the birthday field.
  InputDecoration _filledDecoration({required String hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: AppColors.gray, fontSize: 14),
      filled: true,
      fillColor: AppColors.softBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.green, width: 1.2),
      ),
    );
  }

  // Builds the underline style used by the username field.
  InputDecoration _underlineDecoration({required String hintText}) {
    return const InputDecoration().copyWith(
      hintText: hintText,
      hintStyle: const TextStyle(color: AppColors.gray, fontSize: 14),
      contentPadding: const EdgeInsets.only(bottom: 10),
      border: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.border, width: 1.2),
      ),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.border, width: 1.2),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.green, width: 1.4),
      ),
    );
  }

  String? get _passwordError => _submitted ? PasswordPolicy.error(_passwordController.text) : null;

  String? get _confirmError {
    if (!_submitted) return null;
    if (_confirmPasswordController.text.isEmpty) return tr('Type your password again.');
    if (_confirmPasswordController.text != _passwordController.text) return tr('The passwords do not match.');
    return null;
  }

  String? get _contactNumberError => _submitted && !PhMobileNumber.isValid(_contactNumberController.text)
      ? tr('Enter a 10-digit mobile number that starts with 9, e.g. 9171234567.')
      : null;

  // "juan dela cruz" and "JUAN DELA CRUZ" are saved as "Juan Dela Cruz";
  // a name typed in mixed case (McArthur, de Leon) is kept as typed.
  void _normalizeName(TextEditingController controller) {
    final normalized = normalizeNameCase(controller.text);
    if (normalized != controller.text) controller.text = normalized;
  }

  Future<void> _createAccount() async {
    _normalizeName(_usernameController);
    _normalizeName(_lastNameController);
    _controller.setUsername(_usernameController.text);
    final firstName = _usernameController.text.trim();
    final lastName = _lastNameController.text.trim();
    // Emails are not case-sensitive; stored lowercase.
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;
    final contactNumber = _contactNumberController.text.trim();
    final region = _controller.selectedRegion;
    final province = _controller.selectedProvince;
    final city = _controller.selectedCity;
    final zipCode = _zipCodeController.text.trim();

    if (firstName.isEmpty ||
        lastName.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        contactNumber.isEmpty ||
        region == null ||
        city == null ||
        zipCode.isEmpty ||
        (!(_controller.isNcr) && province == null)) {
      _showMessage(tr('Please complete all account and address fields'));
      return;
    }

    setState(() => _submitted = true);
    final passwordWrong = _passwordError != null || _confirmError != null;
    if (passwordWrong || _contactNumberError != null) {
      final target = (passwordWrong ? _passwordKey : _contactNumberKey).currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: 0.3, duration: const Duration(milliseconds: 250));
      return;
    }
    if (!_acceptedTerms) return; // the box shows why, in red

    Future<void> signUp(String emailCode) => _authService.register(
          firstName: firstName,
          lastName: lastName,
          email: email,
          password: password,
          contactNumber: PhMobileNumber.international(contactNumber),
          region: region.regionName,
          province: _controller.isNcr ? '' : province!.name,
          cityMunicipality: city.name,
          zipCode: zipCode,
          acceptedTerms: _acceptedTerms,
          emailCode: emailCode,
        );

    setState(() => _isSubmitting = true);
    try {
      await signUp('');
      if (!mounted) return;
      // Replace the whole sign-up flow so Back cannot return to it. Home
      // opens on All, as after a login: the feed shows every listing, and
      // the badge should say so, not name the town just typed in.
      Navigator.of(context).pushAndRemoveUntil(AppShell.route(), (route) => false);
    } on EmailCodeRequired {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VerifyEmailPage(email: email, signUp: signUp)));
    } on SignInSuperseded {
      // Another sign-in finished first and has already opened the app.
    } catch (error) {
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  // Builds the full onboarding form and connects each input to the controller.
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      // Back to the sign-up choices, top left like every other screen.
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: const KuboBackButton(),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 46,
                ),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Let\'s get you started'),
                          style: TextStyle(
                            color: AppColors.black,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('I just wanna know you better, know you better, know you better now'),
                          style: TextStyle(
                            color: AppColors.gray,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 20),
                        LoginFieldSection(
                          label: tr('First Name'),
                          child: TextFormField(
                            controller: _usernameController,
                            onChanged: _controller.setUsername,
                            textCapitalization: TextCapitalization.words,
                            onEditingComplete: () {
                              _normalizeName(_usernameController);
                              FocusScope.of(context).nextFocus();
                            },
                            decoration: _underlineDecoration(
                              hintText: tr('Write your first name here'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          label: tr('Last Name'),
                          child: TextFormField(
                            controller: _lastNameController,
                            textCapitalization: TextCapitalization.words,
                            onEditingComplete: () {
                              _normalizeName(_lastNameController);
                              FocusScope.of(context).nextFocus();
                            },
                            decoration: _underlineDecoration(
                              hintText: tr('Write your last name here'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          label: tr('Email'),
                          child: TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: _underlineDecoration(
                              hintText: 'you@example.com',
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          key: _passwordKey,
                          label: tr('Password'),
                          child: KuboPasswordField(
                            controller: _passwordController,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            onChanged: (_) => setState(() {}),
                            decoration: _underlineDecoration(
                              hintText: tr('Choose a password'),
                            ).copyWith(errorText: _passwordError),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Ticks off each rule as it is typed.
                        KuboPasswordChecklist(controller: _passwordController, showErrors: _submitted),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          label: tr('Confirm Password'),
                          child: KuboPasswordField(
                            controller: _confirmPasswordController,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            onChanged: (_) => setState(() {}),
                            decoration: _underlineDecoration(
                              hintText: tr('Type the same password again'),
                            ).copyWith(errorText: _confirmError),
                          ),
                        ),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          key: _contactNumberKey,
                          label: tr('Contact Number'),
                          child: TextFormField(
                            controller: _contactNumberController,
                            keyboardType: TextInputType.phone,
                            inputFormatters: const [PhMobileNumberFormatter()],
                            onChanged: (_) => setState(() {}),
                            decoration: _underlineDecoration(
                              hintText: '9XXXXXXXXX',
                            ).copyWith(
                              prefixText: '${PhMobileNumber.countryCode} ',
                              // Shows +63 before anything is typed.
                              floatingLabelBehavior: FloatingLabelBehavior.always,
                              errorText: _contactNumberError,
                              errorMaxLines: 2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        LoginFieldSection(
                          label: tr('Region'),
                          child: DropdownButtonFormField<Region>(
                            key: ValueKey(_controller.selectedRegion?.id),
                            value: _controller.selectedRegion,
                            items: _controller.regions
                                .map(
                                  (region) => DropdownMenuItem<Region>(
                                    value: region,
                                    child: Text(region.regionName),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: _controller.setRegion,
                            decoration: _filledDecoration(
                              hintText: tr('Select your region'),
                            ),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            menuMaxHeight: 320,
                            isExpanded: true,
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (!_controller.isNcr)
                          LoginFieldSection(
                            label: tr('Province'),
                            child: DropdownButtonFormField<Province>(
                              key: ValueKey(_controller.selectedProvince?.id),
                              value: _controller.selectedProvince,
                              items: _controller.availableProvinces
                                  .map(
                                    (province) => DropdownMenuItem<Province>(
                                      value: province,
                                      child: Text(province.name),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged:
                                  _controller.selectedRegion == null
                                      ? null
                                      : _controller.setProvince,
                              decoration: _filledDecoration(
                                hintText:
                                    _controller.selectedRegion == null
                                        ? tr('Select a region first')
                                        : tr('Select your province'),
                              ),
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                              ),
                              menuMaxHeight: 320,
                              isExpanded: true,
                            ),
                          ),
                        if (!_controller.isNcr) const SizedBox(height: 18),
                        LoginFieldSection(
                          label: tr('City'),
                          child: DropdownButtonFormField<Municipality>(
                            key: ValueKey(
                              '${_controller.selectedRegion?.id}:${_controller.selectedProvince?.id}',
                            ),
                            value: _controller.selectedCity,
                            items: _controller.availableCities
                                .map(
                                  (city) => DropdownMenuItem<Municipality>(
                                    value: city,
                                    child: Text(city.name),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged:
                                (_controller.selectedRegion == null ||
                                        (!_controller.isNcr &&
                                            _controller.selectedProvince ==
                                                null))
                                    ? null
                                    : _controller.setCity,
                            decoration: _filledDecoration(
                              hintText:
                                  _controller.selectedRegion == null
                                      ? tr('Select a region first')
                                      : (!_controller.isNcr &&
                                          _controller.selectedProvince == null)
                                      ? tr('Select a province first')
                                      : tr('Select your city'),
                            ),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            menuMaxHeight: 320,
                            isExpanded: true,
                          ),
                        ),
                        const SizedBox(height: 18),
                        LoginFieldSection(
                          label: tr('ZIP Code'),
                          child: TextFormField(
                            controller: _zipCodeController,
                            keyboardType: TextInputType.number,
                            maxLength: 4,
                            decoration: _underlineDecoration(
                              hintText: tr('e.g. 1000'),
                            ).copyWith(counterText: ''),
                          ),
                        ),
                        const SizedBox(height: 20),
                        LegalAgreementCheckbox(
                          value: _acceptedTerms,
                          errorText: _submitted && !_acceptedTerms
                              ? tr('Please agree to the Terms of Service and Privacy Policy to create an account.')
                              : null,
                          onChanged: (value) => setState(() => _acceptedTerms = value),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.green,
                              foregroundColor: AppColors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _isSubmitting ? null : _createAccount,
                            child: Text(
                              tr('Create Account'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

import '../../../core/utils/ph_mobile_number.dart';
import '../../../l10n/l10n.dart';

/// Names of the fields [ProfileValidationResult.fieldErrors] can point at.
enum ProfileField { firstName, lastName, contactNumber, bio, location, businessName, businessType }

class ProfileValidationResult {
  const ProfileValidationResult({
    required this.isValid,
    required this.errors,
    this.fieldErrors = const <ProfileField, String>{},
  });

  final bool isValid;
  final List<String> errors;

  /// The first problem with each field, for showing under that field.
  final Map<ProfileField, String> fieldErrors;
}

class ProfileValidation {
  static ProfileValidationResult validate({
    required String firstName,
    required String lastName,
    required String contactNumber,
    required String bio,
    required String location,
    required String businessName,
    required String businessType,
  }) {
    final fieldErrors = <ProfileField, String>{};
    final errors = <String>[];
    void add(ProfileField field, String message) {
      errors.add(message);
      fieldErrors.putIfAbsent(field, () => message);
    }

    if (firstName.trim().isEmpty) {
      add(ProfileField.firstName, tr('First name is required.'));
    }
    if (lastName.trim().isEmpty) {
      add(ProfileField.lastName, tr('Last name is required.'));
    }
    if (contactNumber.trim().isEmpty) {
      add(ProfileField.contactNumber, tr('Contact number is required.'));
    } else if (!PhMobileNumber.isValid(contactNumber)) {
      add(ProfileField.contactNumber, tr('Enter a 10-digit mobile number that starts with 9, e.g. 9171234567.'));
    }
    if (bio.length > 500) {
      add(ProfileField.bio, tr('Bio must be 500 characters or fewer.'));
    }
    if (location.length > 80) {
      add(ProfileField.location, tr('Location must be 80 characters or fewer.'));
    }
    if (businessName.length > 80) {
      add(ProfileField.businessName, tr('Business name must be 80 characters or fewer.'));
    }
    if (businessType.length > 40) {
      add(ProfileField.businessType, tr('Business type must be 40 characters or fewer.'));
    }

    return ProfileValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      fieldErrors: fieldErrors,
    );
  }
}

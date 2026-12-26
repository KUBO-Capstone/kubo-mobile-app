import { Request, Response } from "express";
import { User, UserModel } from "#models/user.model";
import { readPrivacy, sentPrivacy, visibleProfile } from "#utils/profile-visibility";
import { FollowDirection, FollowModel } from "#models/follow.model";
import { OrderModel } from "#models/order.model";
import { deleteStoredImage } from "#controllers/upload.controller";
import { signToken } from "#utils/token";
import { authUserId, refuseSession } from "#middleware/auth.middleware";
import { verifyPassword } from "#utils/password";
import { passwordPolicyError } from "#utils/password-policy";
import { normalizePhMobileNumber } from "#utils/ph-mobile-number";
import { normalizeNameCase } from "#utils/text-format";
import { isUniqueViolation } from "#database/pg";
import { queuePlaceLookups } from "#services/geocoding.service";
import { signedInAnswer } from "#services/session.service";
import { disconnectUser } from "#services/socket.service";
import { sendEmailTaken, signupCodeAllowed } from "#middleware/rateLimiter";
import { canSendMail, sendMail, signupCodeMail } from "#services/mail.service";
import { checkSignupCode, createSignupCode, forgetSignupCode, SIGNUP_CODE_MINUTES, signupCodeRequired } from "#services/signup-code.service";
import { farmAddressProblem } from "#utils/farm-address";
import { reportError } from "#services/error-report.service";

export const getUsers = async (req: Request, res: Response): Promise<void> => {
    const users = await UserModel.findAll();
    res.json({
        success: true,
        data: users.map(({ password_hash: _passwordHash, ...user }) => user),
    });
};

/**
 * The email check of a sign-up whose form is otherwise fine
 * (services/signup-code.service.ts). True when the account may be made;
 * otherwise the answer has been sent. The app sends the whole form twice:
 * with an empty `email_code`, which emails one, then with the code.
 */
const emailConfirmed = async (req: Request, res: Response, email: string): Promise<boolean> => {
    if (!signupCodeRequired()) return true;
    const code: unknown = req.body.email_code;
    // An app from before codes: it has nowhere to type one, so none is sent.
    if (typeof code !== 'string') {
        res.status(403).json({ success: false, message: 'Please update Kubo to create an account with your email, or continue with Google' });
        return false;
    }
    if (code.trim() !== '') {
        if (checkSignupCode(email, code.trim())) return true;
        res.status(400).json({ success: false, message: 'That code is wrong or has expired. Check your newest email from Kubo, or ask for a new code.' });
        return false;
    }
    if (!/^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/.test(email)) {
        res.status(400).json({ success: false, message: 'Enter a valid email address' });
        return false;
    }
    if (!signupCodeAllowed(req, res, email)) return false;
    try {
        if (!canSendMail()) throw new Error('BREVO_API_KEY and MAIL_FROM are not set');
        const language = req.body.language === 'fil' ? 'fil' : 'en';
        await sendMail(signupCodeMail(email, createSignupCode(email), SIGNUP_CODE_MINUTES, language));
    } catch (error) {
        console.error('Could not send a sign-up code:', error);
        reportError('Sign-up email not sent', error);
        res.status(503).json({ success: false, message: 'We could not send your code. Please try again in a few minutes, or continue with Google.' });
        return false;
    }
    // `code` is what the app goes by; the message is never shown.
    res.status(403).json({ success: false, code: 'email_code_required', message: 'Enter the code we emailed you' });
    return false;
};

export const createUser = async (req: Request, res: Response): Promise<void> => {
    const { first_name, last_name, email, password, contact_number, role, region, province, city_municipality, zip_code } = req.body;

    if (!first_name || !last_name || !email || !password || !contact_number ||
        !region || !city_municipality || !zip_code || (region !== 'NCR' && !province)) {
        res.status(400).json({ success: false, message: "All account and address fields are required" });
        return;
    }
    if (typeof first_name !== 'string' || typeof last_name !== 'string' || typeof email !== 'string' ||
        typeof password !== 'string' || typeof contact_number !== 'string') {
        res.status(400).json({ success: false, message: "All account and address fields are required" });
        return;
    }
    // "juan dela cruz" is saved as "Juan Dela Cruz"; emails are kept lower
    // case and passwords exactly as typed. The names are checked as they
    // will be saved, since changing the case can change the length.
    const firstName = normalizeNameCase(first_name);
    const lastName = normalizeNameCase(last_name);
    if (!firstName || !lastName) {
        res.status(400).json({ success: false, message: "All account and address fields are required" });
        return;
    }
    // The form's "I agree to the Terms of Service and Privacy Policy" box,
    // which starts unticked. Recorded with the account (legal_acceptances).
    if (req.body.accepted_terms !== true) {
        res.status(400).json({ success: false, message: "Please agree to the Terms of Service and Privacy Policy to create an account" });
        return;
    }
    // The same rules the sign-up form ticks off as the password is typed.
    const passwordError = passwordPolicyError(password);
    if (passwordError) {
        res.status(400).json({ success: false, message: passwordError });
        return;
    }
    if (typeof zip_code !== 'string' || !/^\d{4}$/.test(zip_code.trim())) {
        res.status(400).json({ success: false, message: "ZIP code must contain exactly 4 digits" });
        return;
    }
    const contactNumber = normalizePhMobileNumber(contact_number);
    if (!contactNumber) {
        res.status(400).json({ success: false, message: "Contact number must be a 10-digit mobile number after +63" });
        return;
    }
    // The users and addresses column limits.
    if (firstName.length > 50 || lastName.length > 50 || email.trim().length > 100 ||
        region.trim().length > 100 || (province ?? '').trim().length > 100 || city_municipality.trim().length > 100) {
        res.status(400).json({ success: false, message: "Account fields exceed their allowed length" });
        return;
    }

    const normalizedEmail = email.trim().toLowerCase();
    if (await UserModel.findByEmail(normalizedEmail)) {
        sendEmailTaken(req, res);
        return;
    }
    if (!(await emailConfirmed(req, res, normalizedEmail))) return;

    // Admins are never self-registered; anything but 'farmer' signs up as a consumer.
    const requestedRole = role === 'farmer' ? role : 'consumer';
    let user: User;
    try {
        user = await UserModel.createWithAddress(
            {
                first_name: firstName,
                last_name: lastName,
                email: normalizedEmail,
                password,
                contact_number: contactNumber,
                role: requestedRole,
            },
            {
                region: region.trim(),
                province: (province ?? '').trim(),
                city_municipality: city_municipality.trim(),
                zip_code: zip_code.trim(),
            },
        );
    } catch (error) {
        // Two sign-ups with the same email racing past the check above.
        if (isUniqueViolation(error, 'uq_users_email_lower')) {
            sendEmailTaken(req, res);
            return;
        }
        throw error;
    }
    forgetSignupCode(normalizedEmail);
    // Registering signs the user in, same as login.
    res.status(201).json({ success: true, data: await signedInAnswer(user) });
};

export const getProfile = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) {
        res.status(400).json({ success: false, message: 'Invalid user ID format' });
        return;
    }
    const user = await UserModel.findProfile(userId);
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    // The follow counts and completed orders are public even on a private
    // profile, like the name: they are what a buyer judges a seller by.
    // Earnings are not here at all; only GET /users/:id/earnings has them,
    // and only for the seller themselves.
    const [follows, completedOrders] = await Promise.all([
        FollowModel.summary(userId, req.authUserId),
        OrderModel.countCompleted(userId),
    ]);
    res.json({ success: true, data: { ...visibleProfile(user, req.authUserId), ...follows, completed_orders: completedOrders } });
};

// POST follows, DELETE unfollows; both answer with the profile's new counts
// so the app can show them without reloading the profile.
const setFollowing = (following: boolean) => async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const followerId = authUserId(res);
    const followeeId = Number(req.params.id);
    if (!Number.isInteger(followeeId) || followeeId <= 0) {
        res.status(400).json({ success: false, message: 'Invalid user ID format' });
        return;
    }
    if (followeeId === followerId) {
        res.status(400).json({ success: false, message: 'You cannot follow yourself' });
        return;
    }
    if (!(await UserModel.isActive(followeeId))) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (following) {
        await FollowModel.follow(followerId, followeeId);
    } else {
        await FollowModel.unfollow(followerId, followeeId);
    }
    res.json({ success: true, data: await FollowModel.summary(followeeId, followerId) });
};

// GET /users/:id/followers and /users/:id/following. The owner always sees
// their own lists; anyone else only while the profile is public and the
// owner has not hidden the lists in Privacy settings.
const listFollows = (direction: FollowDirection) => async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) {
        res.status(400).json({ success: false, message: 'Invalid user ID format' });
        return;
    }
    const user = await UserModel.findById(userId);
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    const privacy = readPrivacy(user.profile_privacy);
    if (req.authUserId !== userId && (!privacy.public_profile || !privacy.show_follow_lists)) {
        res.status(403).json({ success: false, message: `${user.first_name} turned off their ${direction} list.` });
        return;
    }
    res.json({ success: true, data: await FollowModel.list(userId, direction, req.authUserId) });
};

export const getFollowers = listFollows('followers');
export const getFollowing = listFollows('following');

export const followUser = setFollowing(true);
export const unfollowUser = setFollowing(false);

export const updateProfile = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    // Names and the short profile fields are saved in one consistent case
    // (text-format.ts); the bio is prose and stays as written.
    const nameField = (value: unknown): string => (typeof value === 'string' ? normalizeNameCase(value) : '');
    const firstName = nameField(req.body.first_name);
    const lastName = nameField(req.body.last_name);
    const typedNumber = typeof req.body.contact_number === 'string' ? req.body.contact_number.trim() : '';
    const bio = typeof req.body.bio === 'string' ? req.body.bio.trim() : '';
    const location = nameField(req.body.location);
    const businessName = nameField(req.body.business_name);
    const businessType = nameField(req.body.business_type);
    // Only the settings sent change; the rest keep their saved value (or the
    // default when never saved). Left out entirely (Edit Profile sends no
    // privacy), nothing changes. An app that predates a setting must not
    // switch it back on.
    const profilePrivacy = sentPrivacy(req.body.profile_privacy);
    if (!Number.isInteger(userId) || userId <= 0) {
        res.status(400).json({ success: false, message: 'Name and contact number are required' });
        return;
    }
    // The same rule as sign-up, for a number that changes. The app's privacy
    // switches send the whole saved profile along, so what is already missing
    // or was saved before the rule is kept: a new Google account can lack a
    // last name and a number, and that must not stop someone from hiding
    // their profile. Edit Profile asks for them itself.
    let contactNumber = normalizePhMobileNumber(typedNumber);
    if (!firstName || !lastName || contactNumber === null) {
        const saved = await UserModel.findById(userId);
        const removesName = (!firstName && saved?.first_name.trim()) || (!lastName && saved?.last_name.trim());
        const keepsNumber = contactNumber !== null || saved?.contact_number.trim() === typedNumber;
        if (!saved || removesName || !keepsNumber) {
            res.status(400).json({
                success: false,
                message: saved && !removesName && typedNumber
                    ? 'Contact number must be a 10-digit mobile number after +63'
                    : 'Name and contact number are required',
            });
            return;
        }
        contactNumber ??= saved.contact_number;
    }
    if (firstName.length > 50 || lastName.length > 50 || bio.length > 500 || location.length > 80 || businessName.length > 80 || businessType.length > 40) {
        res.status(400).json({ success: false, message: 'Profile fields exceed their allowed length' });
        return;
    }
    const user = await UserModel.updateProfile(userId, {
        first_name: firstName,
        last_name: lastName,
        contact_number: contactNumber,
        bio,
        location,
        business_name: businessName,
        business_type: businessType,
        profile_privacy: profilePrivacy,
    });
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    res.json({ success: true, data: visibleProfile(await UserModel.findProfile(userId), userId) });
};

export const changePassword = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    const currentPassword = typeof req.body.current_password === 'string' ? req.body.current_password : '';
    const newPassword = typeof req.body.new_password === 'string' ? req.body.new_password : '';
    if (!Number.isInteger(userId) || userId <= 0) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (userId !== authUserId(res)) {
        res.status(403).json({ success: false, message: "You can only change your own password" });
        return;
    }
    const user = await UserModel.findById(userId);
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (!(await verifyPassword(currentPassword, user.password_hash))) {
        res.status(401).json({ success: false, message: 'Current password is incorrect' });
        return;
    }
    const passwordError = passwordPolicyError(newPassword);
    if (passwordError) {
        res.status(400).json({ success: false, message: `New ${passwordError.charAt(0).toLowerCase()}${passwordError.slice(1)}` });
        return;
    }
    // Signs the account out everywhere: whoever else holds a token (a lost
    // phone, a stolen session) is out from their next request, and live
    // chat connections close now. This device carries on with the new token.
    const tokenVersion = await UserModel.updatePassword(userId, newPassword, res.locals.tokenVersion as number);
    if (tokenVersion === undefined) {
        refuseSession(res);
        return;
    }
    disconnectUser(userId);
    res.json({ success: true, data: { message: 'Password updated successfully', token: signToken(userId, user.role, tokenVersion) } });
};

// Deleting the signed-in account, as Account Settings > Delete Account does
// and the Privacy Policy promises. Asks for the password again (or, for a
// Google-only account, the word DELETE), so a session left open on someone
// else's phone cannot do it. Refused while orders are still in progress.
export const deleteAccount = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    const user = await UserModel.findById(userId);
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (user.password_hash !== '') {
        const password = typeof req.body?.password === 'string' ? req.body.password : '';
        if (!(await verifyPassword(password, user.password_hash))) {
            res.status(401).json({ success: false, message: 'Password is incorrect' });
            return;
        }
    } else if (req.body?.confirm !== 'DELETE') {
        res.status(400).json({ success: false, message: 'Type DELETE to confirm' });
        return;
    }
    const deleted = await UserModel.deleteAccount(userId);
    if (deleted === 'open_orders') {
        res.status(409).json({ success: false, message: 'You have orders still in progress. Finish or cancel them before deleting your account.' });
        return;
    }
    if (!deleted) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    // Tokens of a deleted account are refused from now on; live chat
    // connections are closed here.
    disconnectUser(userId);
    if (deleted.profilePhotoUrl) void deleteStoredImage(deleted.profilePhotoUrl, 'profiles');
    res.json({ success: true, data: { message: 'Your account has been deleted.' } });
};

// The photo is already checked and in S3 (receiveImages in user.routes.ts).
export const uploadProfilePhoto = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    const [photoUrl] = (res.locals.uploadedImages as string[] | undefined) ?? [];
    if (!Number.isInteger(userId) || userId <= 0 || !photoUrl) {
        res.status(400).json({ success: false, message: 'A profile photo is required' });
        return;
    }
    const existingUser = await UserModel.findById(userId);
    if (!existingUser) {
        void deleteStoredImage(photoUrl, 'profiles');
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    const user = await UserModel.setProfilePhoto(userId, photoUrl);
    if (!user) {
        // Deleted meanwhile: the new photo is not kept.
        void deleteStoredImage(photoUrl, 'profiles');
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (existingUser.profile_photo_url) void deleteStoredImage(existingUser.profile_photo_url, 'profiles');
    res.json({ success: true, data: visibleProfile(user, userId) });
};

export const deleteProfilePhoto = async (req: Request<{ id: string }>, res: Response): Promise<void> => {
    const userId = Number(req.params.id);
    const user = await UserModel.findById(userId);
    if (!user) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    if (user.profile_photo_url) void deleteStoredImage(user.profile_photo_url, 'profiles');
    const updated = await UserModel.setProfilePhoto(userId, null);
    if (!updated) {
        res.status(404).json({ success: false, message: 'User not found' });
        return;
    }
    res.json({ success: true, data: visibleProfile(updated, userId) });
};

// Builds the addresses row payload shared by the pickup and farm endpoints.
const readAddressBody = (body: Record<string, any>) => ({
    region: body.region,
    province: body.province,
    city_municipality: body.city_municipality,
    barangay: body.barangay,
    zip_code: body.zip_code,
    street_details: body.street_details || null,
    landmark: body.landmark || null,
    latitude: body.latitude ?? null,
    longitude: body.longitude ?? null,
});

// The addresses column limits: Postgres refuses anything longer.
const addressTooLong = (address: ReturnType<typeof readAddressBody>): boolean => {
    const longerThan = (value: unknown, max: number) => typeof value === 'string' && value.length > max;
    return [address.region, address.province, address.city_municipality, address.barangay].some((value) => longerThan(value, 100))
        || [address.street_details, address.landmark].some((value) => longerThan(value, 255))
        || longerThan(address.zip_code, 4);
};
const addressTooLongMessage = 'Address fields exceed their allowed length';

// The signed-in account's own farm, with its exact pin and verification
// status; data is null when they have not added one. Nobody else reads it:
// others only ever see the farm's town, or its pin once it is verified.
export const getFarmAddress = async (req: Request<{ id: string }>, res: Response) => {
    const userId = Number(req.params.id);
    if (userId !== authUserId(res)) {
        return res.status(403).json({ success: false, message: "You can only see your own farm address" });
    }
    res.json({ success: true, data: await UserModel.findFarm(userId) });
};

// Adds or moves the signed-in account's farm (see UserModel.setFarmAddress).
// Answers with the farm as saved, its verification status included.
export const addFarmAddress = async (req: Request<{ id: string }>, res: Response) => {
    try {
        const userId = parseInt(req.params.id, 10);
        if (isNaN(userId)) {
            return res.status(400).json({ success: false, message: "Invalid user ID format" });
        }
        if (userId !== authUserId(res)) {
            return res.status(403).json({ success: false, message: "You can only change your own farm address" });
        }
        const address = readAddressBody(req.body ?? {});
        const problem = farmAddressProblem(address);
        if (problem) {
            return res.status(400).json({ success: false, message: problem });
        }
        if (addressTooLong(address)) {
            return res.status(400).json({ success: false, message: addressTooLongMessage });
        }

        const farm = await UserModel.setFarmAddress(userId, address);
        if (farm === undefined) {
            return res.status(404).json({ success: false, message: "User not found" });
        }
        // The seller's listings may now be in a town the map has no point for.
        queuePlaceLookups();
        res.json({ success: true, data: farm });
    } catch (error) {
        console.error("Error setting farm address:", error);
        reportError('A request failed', error, { req, status: 500 });
        res.status(500).json({ success: false, message: "Failed to set farm address" });
    }
};

export const addUserAddress = async (req: Request<{ id: string }>, res: Response) => {
    try {
        const userId = parseInt(req.params.id, 10);

        if (isNaN(userId)) {
            return res.status(400).json({ error: "Invalid user ID format" });
        }
        if (userId !== authUserId(res)) {
            return res.status(403).json({ success: false, message: "You can only change your own address" });
        }
        const address = readAddressBody(req.body);
        if (addressTooLong(address)) {
            return res.status(400).json({ success: false, message: addressTooLongMessage });
        }
        const addressId = await UserModel.setPreferredAddress(userId, address);
        if (addressId === undefined) {
            return res.status(404).json({ success: false, message: "User not found" });
        }
        queuePlaceLookups();

        res.status(201).json({
            success: true,
            data: visibleProfile(await UserModel.findProfile(userId), userId),
            message: "Address updated successfully",
            addressId
        });
    } catch (error) {
        console.error("Error setting address:", error);
        reportError('A request failed', error, { req, status: 500 });
        res.status(500).json({ error: "Failed to update address" });
    }
};

export const updateUserAddress = async (req: Request<{ id: string }>, res: Response) => {
    const userId = Number(req.params.id);
    const addressId = Number(req.body.address_id);
    if (!Number.isInteger(userId) || !Number.isInteger(addressId)) {
        res.status(400).json({ success: false, message: 'Invalid user or address ID' });
        return;
    }
    if (userId !== authUserId(res)) {
        res.status(403).json({ success: false, message: 'You can only change your own address' });
        return;
    }
    const address = readAddressBody(req.body);
    if (addressTooLong(address)) {
        res.status(400).json({ success: false, message: addressTooLongMessage });
        return;
    }
    if (!(await UserModel.updateAddress(userId, addressId, address))) {
        res.status(404).json({ success: false, message: 'Address not found' });
        return;
    }
    queuePlaceLookups();
    res.json({ success: true, data: visibleProfile(await UserModel.findProfile(userId), userId) });
};

export const choosePreferredAddress = async (req: Request<{ id: string }>, res: Response) => {
    const userId = Number(req.params.id);
    const addressId = Number(req.body.address_id);
    if (!Number.isInteger(userId) || !Number.isInteger(addressId)) {
        res.status(400).json({ success: false, message: 'Invalid user or address ID' });
        return;
    }
    if (!(await UserModel.choosePreferredAddress(userId, addressId))) {
        res.status(404).json({ success: false, message: 'Address not found' });
        return;
    }
    queuePlaceLookups();
    res.json({ success: true, data: visibleProfile(await UserModel.findProfile(userId), userId) });
};
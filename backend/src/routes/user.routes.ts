import { Router } from "express";
import { getUsers, createUser, deleteAccount, addUserAddress, addFarmAddress, getFarmAddress, getProfile, updateProfile, uploadProfilePhoto, deleteProfilePhoto, changePassword, updateUserAddress, choosePreferredAddress, followUser, unfollowUser, getFollowers, getFollowing } from "#controllers/user.controller";
import { getUserReviews } from "#controllers/review.controller";
import { getEarnings } from "#controllers/earnings.controller";
import { getFulfillment, updateFulfillment } from "#controllers/fulfillment.controller";
import { requireAdmin, requireAuth, requireOwner } from "#middleware/auth.middleware";
import { receiveImages } from "#controllers/upload.controller";
import { passwordChangeLimiter, registerLimiter, takenEmailLimiter, uploadLimiter } from "#middleware/rateLimiter";

const router = Router();
const receiveProfilePhoto = receiveImages({
    field: 'photo',
    folder: 'profiles',
    maxFiles: 1,
    maxBytes: 5 * 1024 * 1024,
    messages: {
        LIMIT_FILE_SIZE: 'Profile photo must be 5 MB or smaller',
        LIMIT_FILE_COUNT: 'Choose one profile photo',
        LIMIT_UNEXPECTED_FILE: 'Choose one profile photo',
    },
});

// Every account with its email and phone number: admins only. The app never
// lists users; this is here for an admin panel.
router.get('/', requireAuth, requireAdmin, getUsers);
// Same sign-up as POST /auth/register, and the same count of sign-ups.
router.post('/', registerLimiter, takenEmailLimiter, createUser);

// Everything below needs a signed-in user, reading profiles included: a
// profile can carry a contact number its owner chose to show to Kubo
// users, and nobody should be able to collect those, or everyone's name
// and photo, without an account by walking the ids. A profile someone
// shares is shown to anyone through its share link (share.routes.ts), with
// less on it.
router.use(requireAuth);
router.get('/:id/profile', getProfile);
router.patch('/:id/profile', requireOwner, updateProfile);
// The signed-in user follows or unfollows :id.
router.post('/:id/follow', followUser);
router.delete('/:id/follow', unfollowUser);
// Who follows :id, and whom :id follows. Hidden from others when :id turned
// the lists off (or made the profile private); the owner always sees them.
router.get('/:id/followers', getFollowers);
router.get('/:id/following', getFollowing);
router.get('/:id/reviews', getUserReviews);
// The seller's figures: only ever for the seller themselves.
router.get('/:id/earnings', requireOwner, getEarnings);
// Centers and couriers the seller works with; buyers read it, the seller sets it.
router.get('/:id/fulfillment', getFulfillment);
router.put('/:id/fulfillment', requireOwner, updateFulfillment);
router.post('/:id/profile/photo', requireOwner, uploadLimiter, receiveProfilePhoto, uploadProfilePhoto);
router.delete('/:id/profile/photo', requireOwner, deleteProfilePhoto);
router.post('/:id/address', requireOwner, addUserAddress);
router.put('/:id/address', requireOwner, addUserAddress);
router.patch('/:id/address', requireOwner, updateUserAddress);
router.patch('/:id/preferred-address', requireOwner, choosePreferredAddress);
// The account's own farm: its exact pin and whether an admin verified it.
router.get('/:id/farm-address', requireOwner, getFarmAddress);
router.post('/:id/farm-address', requireOwner, addFarmAddress);
router.put('/:id/farm-address', requireOwner, addFarmAddress);
router.patch('/:id/password', requireOwner, passwordChangeLimiter, changePassword);
// Wrong passwords here count with those for a password change.
router.delete('/:id', requireOwner, passwordChangeLimiter, deleteAccount);

export default router;

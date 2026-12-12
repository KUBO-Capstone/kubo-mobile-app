import { Router } from "express";
import { getUsers, createUser, deleteAccount, addUserAddress, addFarmAddress, getProfile, updateProfile, uploadProfilePhoto, deleteProfilePhoto, changePassword, updateUserAddress, choosePreferredAddress, followUser, unfollowUser, getFollowers, getFollowing } from "#controllers/user.controller";
import { getUserReviews } from "#controllers/review.controller";
import { getEarnings } from "#controllers/earnings.controller";
import { getFulfillment, updateFulfillment } from "#controllers/fulfillment.controller";
import { attachAuth, requireAdmin, requireAuth, requireOwner } from "#middleware/auth.middleware";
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
router.get('/:id/profile', attachAuth, getProfile);
router.patch('/:id/profile', requireAuth, requireOwner, updateProfile);
// The signed-in user follows or unfollows :id.
router.post('/:id/follow', requireAuth, followUser);
router.delete('/:id/follow', requireAuth, unfollowUser);
// Who follows :id, and whom :id follows. Hidden from others when :id turned
// the lists off (or made the profile private); the owner always sees them.
router.get('/:id/followers', attachAuth, getFollowers);
router.get('/:id/following', attachAuth, getFollowing);
router.get('/:id/reviews', getUserReviews);
// The seller's figures: only ever for the seller themselves.
router.get('/:id/earnings', requireAuth, requireOwner, getEarnings);
// Centers and couriers the seller works with; buyers read it, the seller sets it.
router.get('/:id/fulfillment', getFulfillment);
router.put('/:id/fulfillment', requireAuth, requireOwner, updateFulfillment);
router.post('/:id/profile/photo', requireAuth, requireOwner, uploadLimiter, receiveProfilePhoto, uploadProfilePhoto);
router.delete('/:id/profile/photo', requireAuth, requireOwner, deleteProfilePhoto);
router.post('/:id/address', requireAuth, requireOwner, addUserAddress);
router.put('/:id/address', requireAuth, requireOwner, addUserAddress);
router.patch('/:id/address', requireAuth, requireOwner, updateUserAddress);
router.patch('/:id/preferred-address', requireAuth, requireOwner, choosePreferredAddress);
router.post('/:id/farm-address', requireAuth, requireOwner, addFarmAddress);
router.put('/:id/farm-address', requireAuth, requireOwner, addFarmAddress);
router.patch('/:id/password', requireAuth, requireOwner, passwordChangeLimiter, changePassword);
// Wrong passwords here count with those for a password change.
router.delete('/:id', requireAuth, requireOwner, passwordChangeLimiter, deleteAccount);

export default router;

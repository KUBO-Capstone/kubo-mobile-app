// The contact number a sign-up or profile is saved with.
//   npm test
import { before, test, describe } from "node:test";
import assert from "node:assert/strict";
import { normalizePhMobileNumber } from "#utils/ph-mobile-number";

describe("normalizePhMobileNumber", () => {
    test("saves every way of writing a mobile number the same", () => {
        for (const typed of ["+639171234567", "639171234567", "09171234567", "9171234567", " 0917 123-4567 ", "+63 (917) 123 4567"]) {
            assert.equal(normalizePhMobileNumber(typed), "+639171234567", typed);
        }
    });

    test("refuses numbers that are too short, too long or not mobile", () => {
        for (const typed of ["", "12", "+6312", "917123456", "0917123456", "91712345678", "+638171234567", "+19171234567", "9171234abc"]) {
            assert.equal(normalizePhMobileNumber(typed), null, typed);
        }
    });
});

describe("saving a profile", () => {
    let UserModel: typeof import("#models/user.model").UserModel;
    let saveProfile: typeof import("#controllers/user.controller").updateProfile;

    // The database is never reached; the settings only let the modules load.
    before(async () => {
        Object.assign(process.env, {
            PGHOST: "127.0.0.1", PGPORT: "1", PGDATABASE: "none", PGUSER: "none", PGPASSWORD: "none", PGSSLMODE: "disable",
            AWS_REGION: "ap-southeast-1", S3_BUCKET: "kubo-test", AUTH_SECRET: "contact-number-test-secret-32-characters",
        });
        ({ UserModel } = await import("#models/user.model"));
        ({ updateProfile: saveProfile } = await import("#controllers/user.controller"));
    });

    /** Saves [contactNumber] over [stored], as a privacy switch or Edit Profile does. */
    const save = async (contactNumber: string, stored = "+639170000000", { lastName = "Santos", storedLastName = "Santos" } = {}) => {
        const saved: string[] = [];
        const { updateProfile, findProfile, findById } = UserModel;
        UserModel.findById = (async () => ({
            user_id: 7, first_name: "Juan", last_name: storedLastName, contact_number: stored,
        })) as unknown as typeof findById;
        UserModel.updateProfile = (async (_id: number, input: { contact_number: string }) => {
            saved.push(input.contact_number);
            return { user_id: 7 };
        }) as unknown as typeof updateProfile;
        UserModel.findProfile = (async () => ({ user_id: 7 })) as unknown as typeof findProfile;
        const answer = { status: 200, body: {} as { message?: string } };
        const res = {
            status(code: number) { answer.status = code; return this; },
            json(body: { message?: string }) { answer.body = body; return this; },
        };
        try {
            await saveProfile(
                { params: { id: "7" }, body: { first_name: "Juan", last_name: lastName, contact_number: contactNumber, profile_privacy: { public_profile: false } } } as never,
                res as never,
            );
        } finally {
            Object.assign(UserModel, { updateProfile, findProfile, findById });
        }
        return { ...answer, saved };
    };

    test("refuses a 2-digit contact number and saves nothing", async () => {
        const { status, body, saved } = await save("12");
        assert.equal(status, 400);
        assert.equal(body.message, "Contact number must be a 10-digit mobile number after +63");
        assert.deepEqual(saved, []);
    });

    test("saves an older app's 09 number with +63", async () => {
        const { status, saved } = await save("09171234567");
        assert.equal(status, 200);
        assert.deepEqual(saved, ["+639171234567"]);
    });

    test("keeps a number from before the rule when it is not changed, so privacy can still be saved", async () => {
        for (const old of ["0281234567", "12", ""]) {
            const { status, saved } = await save(old, old);
            assert.equal(status, 200, old);
            assert.deepEqual(saved, [old]);
        }
    });

    test("saves privacy for a Google account with no last name, with or without a number", async () => {
        const noLastName = { lastName: "", storedLastName: "" };
        for (const number of ["", "+639171234567"]) {
            const { status, saved } = await save(number, number, noLastName);
            assert.equal(status, 200, number);
            assert.deepEqual(saved, [number]);
        }
    });

    test("refuses removing a saved last name", async () => {
        const { status, body, saved } = await save("+639171234567", "+639171234567", { lastName: "" });
        assert.equal(status, 400);
        assert.equal(body.message, "Name and contact number are required");
        assert.deepEqual(saved, []);
    });

    test("refuses changing an old number to another wrong one, or removing a number", async () => {
        assert.equal((await save("0287654321", "0281234567")).status, 400);
        const removed = await save("", "+639171234567");
        assert.equal(removed.status, 400);
        assert.equal(removed.body.message, "Name and contact number are required");
        assert.deepEqual(removed.saved, []);
    });
});

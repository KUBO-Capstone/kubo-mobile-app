// What account routes must never give away, and a password change that lost
// its session on the way. The database is never reached.
//   npm test
import { before, describe, test } from "node:test";
import assert from "node:assert/strict";

type Handler = (req: never, res: never) => Promise<unknown>;

let UserModel: typeof import("#models/user.model").UserModel;
let controller: typeof import("#controllers/user.controller");
let hashPassword: typeof import("#utils/password").hashPassword;

before(async () => {
    Object.assign(process.env, {
        PGHOST: "127.0.0.1", PGPORT: "1", PGDATABASE: "none", PGUSER: "none", PGPASSWORD: "none", PGSSLMODE: "disable",
        AWS_REGION: "ap-southeast-1", S3_BUCKET: "kubo-test", AUTH_SECRET: "account-secrets-test-secret-32-characters",
        GEOCODING_ENABLED: "false",
    });
    ({ UserModel } = await import("#models/user.model"));
    controller = await import("#controllers/user.controller");
    ({ hashPassword } = await import("#utils/password"));
});

/** Runs [handler] as user 7 with [stubs] in place of the model's functions. */
const call = async (handler: Handler, body: unknown, stubs: Record<string, unknown>) => {
    const originals = Object.fromEntries(Object.keys(stubs).map((key) => [key, UserModel[key as keyof typeof UserModel]]));
    const answer = { status: 200, body: {} as Record<string, unknown>, headers: {} as Record<string, string> };
    const res = {
        locals: { userId: 7, tokenVersion: 4 },
        set(name: string, value: string) { answer.headers[name] = value; return this; },
        status(code: number) { answer.status = code; return this; },
        json(sent: Record<string, unknown>) { answer.body = sent; return this; },
    };
    Object.assign(UserModel, stubs);
    try {
        await handler({ params: { id: "7" }, body } as never, res as never);
    } finally {
        Object.assign(UserModel, originals);
    }
    return answer;
};

describe("changing an address", () => {
    const stubs = {
        findProfile: async () => ({ user_id: 7, first_name: "Juan", password_hash: "scrypt$salt$key", addresses: [{ address_id: 3 }] }),
        updateAddress: async () => true,
        choosePreferredAddress: async () => true,
    };

    test("answers with the owner's profile, without the password hash", async () => {
        for (const handler of [controller.updateUserAddress, controller.choosePreferredAddress]) {
            const { status, body } = await call(handler as Handler, { address_id: 3 }, stubs);
            assert.equal(status, 200);
            const data = body.data as Record<string, unknown>;
            assert.equal(data.first_name, "Juan");
            assert.deepEqual(data.addresses, [{ address_id: 3 }]);
            assert.ok(!JSON.stringify(body).includes("scrypt"), handler.name);
        }
    });
});

describe("changing the password", () => {
    test("is refused when the account was signed out while it was under way", async () => {
        const passwordHash = await hashPassword("Old-pass1");
        const versions: unknown[] = [];
        const { status, headers } = await call(
            controller.changePassword as Handler,
            { current_password: "Old-pass1", new_password: "New-pass1" },
            {
                findById: async () => ({ user_id: 7, role: "consumer", password_hash: passwordHash }),
                updatePassword: async (_id: number, _password: string, version: number) => { versions.push(version); return undefined; },
            },
        );
        assert.deepEqual(versions, [4], "only the session that asked may change it");
        assert.equal(status, 401);
        assert.match(headers["WWW-Authenticate"], /invalid_token/);
    });
});

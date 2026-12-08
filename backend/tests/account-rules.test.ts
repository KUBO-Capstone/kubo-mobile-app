// Sign-up and profile rules: how names are saved, what a password needs, and
// where a tapped notification leads.
//   npm test
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { normalizeNameCase, titleCase } from "#utils/text-format";
import { PASSWORD_RULES, passwordPolicyError, unmetPasswordRules } from "#utils/password-policy";
import { notificationTarget } from "#services/notification-target";

describe("normalizeNameCase", () => {
    test("title-cases a name typed all in lower case", () => {
        assert.equal(normalizeNameCase("juan dela cruz"), "Juan Dela Cruz");
    });

    test("title-cases a name typed all in capitals", () => {
        assert.equal(normalizeNameCase("JUAN DELA CRUZ"), "Juan Dela Cruz");
    });

    test("keeps a name the person typed in mixed case", () => {
        assert.equal(normalizeNameCase("McArthur"), "McArthur");
        assert.equal(normalizeNameCase("Maria dela Cruz"), "Maria dela Cruz");
    });

    test("trims and collapses spaces", () => {
        assert.equal(normalizeNameCase("  juan   dela  cruz "), "Juan Dela Cruz");
    });

    test("starts a new word after a hyphen or apostrophe, like Postgres initcap", () => {
        assert.equal(normalizeNameCase("o'brien"), "O'Brien");
        assert.equal(normalizeNameCase("ANNE-MARIE"), "Anne-Marie");
        assert.equal(titleCase("purok 3a"), "Purok 3a");
    });

    test("handles letters outside ASCII", () => {
        assert.equal(normalizeNameCase("PEÑAFLORIDA"), "Peñaflorida");
        assert.equal(normalizeNameCase("ñino"), "Ñino");
    });

    test("keeps an accent typed as its own character with its letter", () => {
        // "renée" with the accent as U+0301; hyphens and apostrophes still
        // start a new word.
        assert.equal(normalizeNameCase("renée o'brien-smith"), "Renée O'Brien-Smith");
    });

    test("leaves values with no letters alone", () => {
        assert.equal(normalizeNameCase("123"), "123");
        assert.equal(normalizeNameCase(""), "");
    });
});

describe("password policy", () => {
    test("accepts a password that meets every rule", () => {
        assert.equal(passwordPolicyError("Kubo2024!"), null);
    });

    test("names each rule a password breaks", () => {
        assert.deepEqual(unmetPasswordRules("kubo").map((rule) => rule.key), ["length", "uppercase", "number", "special"]);
        assert.deepEqual(unmetPasswordRules("KUBOKUBO1!").map((rule) => rule.key), ["lowercase"]);
        assert.deepEqual(unmetPasswordRules("Kubokubo!").map((rule) => rule.key), ["number"]);
        assert.deepEqual(unmetPasswordRules("Kubokubo1").map((rule) => rule.key), ["special"]);
    });

    test("does not count a space as the special character", () => {
        assert.deepEqual(unmetPasswordRules("Kubo kubo1").map((rule) => rule.key), ["special"]);
    });

    test("spells the missing rules out in one sentence", () => {
        assert.equal(passwordPolicyError("Kubokubo"), "Password must have a number and a special character (e.g. ! @ # $)");
        assert.equal(passwordPolicyError("Kubo1!"), "Password must have at least 8 characters");
    });

    test("refuses an overly long password", () => {
        assert.match(passwordPolicyError(`Aa1!${"x".repeat(200)}`) ?? "", /at most 128/);
    });

    test("lists the rules in the order the app shows them", () => {
        assert.deepEqual(PASSWORD_RULES.map((rule) => rule.key), ["length", "uppercase", "lowercase", "number", "special"]);
    });
});

describe("notificationTarget", () => {
    const ids = { conversation_id: 7, negotiation_id: 3, order_id: null };

    test("a chat message opens its thread", () => {
        assert.deepEqual(notificationTarget("New Message", ids), { type: "message", conversation_id: 7, negotiation_id: 3, order_id: null });
    });

    test("an offer opens the thread it is in", () => {
        assert.equal(notificationTarget("New Offer", ids)?.type, "offer");
        assert.equal(notificationTarget("Offer Update", ids)?.type, "offer");
    });

    test("an order update or review opens the order", () => {
        const order = { conversation_id: 7, negotiation_id: 3, order_id: 12 };
        assert.deepEqual(notificationTarget("Order Update", order), { type: "order", conversation_id: 7, negotiation_id: 3, order_id: 12 });
        assert.equal(notificationTarget("Delivered", order)?.type, "order");
        assert.equal(notificationTarget("New Review", { order_id: 12 })?.type, "review");
    });

    test("is null when there is nothing to open", () => {
        assert.equal(notificationTarget("New Message", {}), null);
        assert.equal(notificationTarget("Order Update", { conversation_id: 7 }), null);
    });
});

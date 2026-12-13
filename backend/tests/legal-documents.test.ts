import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {
    fillPlaceholders, LEGAL_VERSION, legalDocument, legalDocumentHtml, missingOperatorDetails, parseMarkdown,
} from "#legal/legal-documents";

const config = JSON.parse(fs.readFileSync(path.resolve(__dirname, '../legal/legal.json'), 'utf8'));
const text = (slug: 'terms' | 'privacy' | 'account-deletion') =>
    legalDocument(slug).blocks.map((block) => block.content.map((part) => part.text).join('')).join('\n');

test('all three documents load, titled by their first heading, at the configured version', () => {
    assert.equal(legalDocument('terms').title, 'Terms of Service');
    assert.equal(legalDocument('privacy').title, 'Privacy Policy');
    assert.equal(legalDocument('account-deletion').title, 'Deleting your Kubo account');
    assert.equal(LEGAL_VERSION, config.version);
    for (const slug of ['terms', 'privacy', 'account-deletion'] as const) {
        assert.equal(legalDocument(slug).version, config.version);
        assert.doesNotMatch(text(slug), /\{\{|\}\}/, `${slug} has an unfilled placeholder`);
        assert.match(text(slug), new RegExp(`Effective ${config.effectiveDate}`));
    }
});

test('operator details nobody has filled in show as such, and are reported', () => {
    const blank = { version: 'v', effectiveDate: 'today', operator: { name: '', address: '', contactEmail: '', dpoName: '', dpoEmail: '', venue: '' } };
    assert.equal(fillPlaceholders('Run by {{operator.name}}.', blank), "Run by [to be filled in: the operator's legal name].");
    const filled = { ...blank, operator: { ...blank.operator, name: 'Kubo Agri Inc.' } };
    assert.equal(fillPlaceholders('Run by {{ operator.name }}, {{effectiveDate}}.', filled), 'Run by Kubo Agri Inc., today.');
    const unfilled = Object.values(config.operator as Record<string, string>).filter((value) => !value.trim()).length;
    assert.equal(missingOperatorDetails().length, unfilled);
});

test('a misspelt or broken placeholder stops the documents loading', () => {
    const blank = { version: 'v', effectiveDate: 'today', operator: { name: '', address: '', contactEmail: '', dpoName: '', dpoEmail: '', venue: '' } };
    assert.throws(() => fillPlaceholders('{{operator.nmae}}', blank), /Unknown placeholder/);
    assert.throws(() => fillPlaceholders('{{operator.name}', blank), /broken/);
});

test('the markdown subset: headings, paragraphs, both lists, bold', () => {
    assert.deepEqual(parseMarkdown('# Title\n\nOne\nline.\n\n## Part\n- **Bold** item\n1. First'), [
        { type: 'h1', content: [{ text: 'Title' }] },
        { type: 'p', content: [{ text: 'One line.' }] },
        { type: 'h2', content: [{ text: 'Part' }] },
        { type: 'li', content: [{ text: 'Bold', bold: true }, { text: ' item' }] },
        { type: 'ol', number: 1, content: [{ text: 'First' }] },
    ]);
});

test('the web page escapes text and links the other documents', () => {
    const html = legalDocumentHtml('privacy');
    assert.match(html, /<title>Privacy Policy · Kubo<\/title>/);
    assert.match(html, /href="\/legal\/terms"/);
    assert.match(html, /href="\/legal\/account-deletion"/);
    assert.doesNotMatch(html, /<script/i);
    assert.match(html, /<ul>[\s\S]*<li>/);
});

// What a privacy notice must cover under the Data Privacy Act and the
// National Privacy Commission's rules, so an edit cannot drop one unnoticed.
test('the privacy policy keeps what the Data Privacy Act asks of it', () => {
    const policy = text('privacy');
    for (const required of [
        /personal information controller/,           // who is responsible
        /Data Protection Officer/,                   // how to reach them
        /legal basis|section 12/i,                   // why it is lawful
        /Singapore/,                                 // where it is stored
        /How long we keep it/,                       // retention
        /National Privacy Commission/,               // where to complain
        /72 hours/,                                  // breach notification
        /Data portability/,                          // the rights
        /Delete Account/,                            // how to erase
        /18/,                                        // age
        /do not use cookies/,                        // no cookie policy needed
    ]) assert.match(policy, required);
});

test('the terms say Kubo is not a party to the sales and name the governing law', () => {
    const terms = text('terms');
    assert.match(terms, /not a party to the sales/);
    assert.match(terms, /Internet Transactions Act/);
    assert.match(terms, /laws of the Philippines/);
    assert.match(terms, /at least 18/);
});

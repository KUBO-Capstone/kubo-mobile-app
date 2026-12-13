import fs from 'fs';
import path from 'path';

// The Terms of Service, Privacy Policy and account-deletion page: one copy
// each, in backend/legal/*.md, served as web pages at /legal/<slug> (the
// app stores want public URLs) and as blocks the app draws itself at
// GET /api/legal/<slug>.
//
// backend/legal/legal.json holds the version and the operator's details,
// which the documents name as {{operator.name}} and so on. Raise `version`
// whenever a change matters: everyone is then asked to accept again
// (needs_legal_acceptance on the sign-in answer).
//
// The markdown is a small subset, the one these files use: "# " and "## "
// headings, paragraphs, "- " and "1. " list items, and **bold**.

// Resolved from the backend folder so it works from src/ and dist/ alike.
const legalDir = path.resolve(__dirname, '../../legal');

export type LegalSlug = 'terms' | 'privacy' | 'account-deletion';

const files: Record<LegalSlug, string> = {
    terms: 'terms-of-service.md',
    privacy: 'privacy-policy.md',
    'account-deletion': 'account-deletion.md',
};

export const isLegalSlug = (value: string): value is LegalSlug => Object.hasOwn(files, value);

/** A run of text, bold or not. */
export interface Inline { text: string; bold?: true }
export type Block =
    | { type: 'h1' | 'h2' | 'p'; content: Inline[] }
    | { type: 'li'; content: Inline[] }
    | { type: 'ol'; number: number; content: Inline[] };

export interface LegalDocument {
    slug: LegalSlug;
    title: string;
    version: string;
    blocks: Block[];
}

interface LegalConfig {
    version: string;
    effectiveDate: string;
    operator: Record<OperatorField, string>;
}

type OperatorField = 'name' | 'address' | 'contactEmail' | 'dpoName' | 'dpoEmail' | 'venue';

// What a reader sees in place of a detail nobody has filled in yet.
const operatorFieldLabels: Record<OperatorField, string> = {
    name: "the operator's legal name",
    address: "the operator's address",
    contactEmail: 'a contact email',
    dpoName: "the Data Protection Officer's name",
    dpoEmail: "the Data Protection Officer's email",
    venue: 'the city whose courts hear disputes',
};

const readConfig = (): LegalConfig => JSON.parse(fs.readFileSync(path.join(legalDir, 'legal.json'), 'utf8')) as LegalConfig;

/** Fills in {{...}}; throws on a name it does not know, so a typo cannot reach a reader. */
export function fillPlaceholders(markdown: string, config: LegalConfig): string {
    const filled = markdown.replace(/\{\{\s*([\w.]+)\s*\}\}/g, (_match, key: string) => {
        if (key === 'effectiveDate') return config.effectiveDate;
        const field = key.startsWith('operator.') ? key.slice('operator.'.length) as OperatorField : undefined;
        if (!field || !Object.hasOwn(operatorFieldLabels, field)) throw new Error(`Unknown placeholder {{${key}}} in a legal document`);
        return config.operator[field]?.trim() || `[to be filled in: ${operatorFieldLabels[field]}]`;
    });
    if (/\{\{|\}\}/.test(filled)) throw new Error('A legal document has a broken {{placeholder}}');
    return filled;
}

const inline = (text: string): Inline[] =>
    text.split(/(\*\*[^*]+\*\*)/).filter(Boolean).map((part) =>
        part.startsWith('**') && part.endsWith('**') ? { text: part.slice(2, -2), bold: true } : { text: part });

export function parseMarkdown(markdown: string): Block[] {
    const blocks: Block[] = [];
    let paragraph: string[] = [];
    const flush = () => {
        if (paragraph.length) blocks.push({ type: 'p', content: inline(paragraph.join(' ')) });
        paragraph = [];
    };
    for (const raw of markdown.split(/\r?\n/)) {
        const line = raw.trim();
        let match: RegExpMatchArray | null;
        if (!line) {
            flush();
        } else if ((match = line.match(/^(#{1,2}) (.*)$/))) {
            flush();
            blocks.push({ type: match[1] === '#' ? 'h1' : 'h2', content: inline(match[2]) });
        } else if ((match = line.match(/^- (.*)$/))) {
            flush();
            blocks.push({ type: 'li', content: inline(match[1]) });
        } else if ((match = line.match(/^(\d+)\. (.*)$/))) {
            flush();
            blocks.push({ type: 'ol', number: Number(match[1]), content: inline(match[2]) });
        } else {
            paragraph.push(line);
        }
    }
    flush();
    return blocks;
}

const plain = (content: Inline[]): string => content.map((part) => part.text).join('');

function load(): { version: string; documents: Record<LegalSlug, LegalDocument>; missing: string[] } {
    const config = readConfig();
    const documents = {} as Record<LegalSlug, LegalDocument>;
    for (const [slug, file] of Object.entries(files) as [LegalSlug, string][]) {
        const blocks = parseMarkdown(fillPlaceholders(fs.readFileSync(path.join(legalDir, file), 'utf8'), config));
        const heading = blocks.find((block) => block.type === 'h1');
        documents[slug] = { slug, title: heading ? plain(heading.content) : slug, version: config.version, blocks };
    }
    const missing = (Object.keys(operatorFieldLabels) as OperatorField[])
        .filter((field) => !config.operator[field]?.trim())
        .map((field) => operatorFieldLabels[field]);
    return { version: config.version, documents, missing };
}

// Read once, when the server starts: a broken document stops it there.
const loaded = load();

/** The version a user must have accepted; bumped in backend/legal/legal.json. */
export const LEGAL_VERSION = loaded.version;

export const legalDocument = (slug: LegalSlug): LegalDocument => loaded.documents[slug];

/** Operator details the documents still show as "[to be filled in: ...]". */
export const missingOperatorDetails = (): string[] => [...loaded.missing];

const escapeHtml = (text: string): string =>
    text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);

const inlineHtml = (content: Inline[]): string =>
    content.map((part) => (part.bold ? `<strong>${escapeHtml(part.text)}</strong>` : escapeHtml(part.text))).join('');

/** The document as a standalone web page. */
export function legalDocumentHtml(slug: LegalSlug): string {
    const doc = legalDocument(slug);
    const body: string[] = [];
    let list: 'ul' | 'ol' | undefined;
    const closeList = () => {
        if (list) body.push(`</${list}>`);
        list = undefined;
    };
    for (const block of doc.blocks) {
        const kind = block.type === 'li' ? 'ul' : block.type === 'ol' ? 'ol' : undefined;
        if (kind !== list) {
            closeList();
            if (kind) body.push(`<${kind}>`);
            list = kind;
        }
        if (block.type === 'li' || block.type === 'ol') body.push(`<li>${inlineHtml(block.content)}</li>`);
        else body.push(`<${block.type}>${inlineHtml(block.content)}</${block.type}>`);
    }
    closeList();
    const links = (Object.keys(files) as LegalSlug[])
        .map((other) => `<a href="/legal/${other}">${escapeHtml(legalDocument(other).title)}</a>`).join(' · ');
    return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(doc.title)} · Kubo</title>
<style>
body { font: 16px/1.6 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; color: #1d2a1f; max-width: 46rem; margin: 0 auto; padding: 2rem 1.25rem 4rem; }
h1 { color: #2e7d32; font-size: 1.9rem; margin-bottom: 0.25rem; }
h2 { font-size: 1.2rem; margin-top: 2rem; }
nav { font-size: 0.9rem; margin-bottom: 1.5rem; }
a { color: #2e7d32; }
li { margin: 0.35rem 0; }
</style>
</head>
<body>
<nav>${links}</nav>
${body.join('\n')}
</body>
</html>
`;
}

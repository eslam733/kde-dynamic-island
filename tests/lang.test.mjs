// Tests for shared/contents/ui/lang.js. Run: node --test tests/
import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const ui = path.join(path.dirname(new URL(import.meta.url).pathname), '..', 'shared', 'contents', 'ui');
const L = {};
vm.runInNewContext(fs.readFileSync(path.join(ui, 'lang.js'), 'utf8').replace(/^\.pragma library\s*$/m, ''), L);

test('resolveLanguage handles auto locale detection and explicit overrides', () => {
    assert.equal(L.resolveLanguage('auto', 'pt_BR'), 'pt_BR');
    assert.equal(L.resolveLanguage('auto', 'pt_PT'), 'pt_BR');
    assert.equal(L.resolveLanguage('auto', 'pt'), 'pt_BR');
    assert.equal(L.resolveLanguage('auto', 'ar_EG'), 'ar');
    assert.equal(L.resolveLanguage('auto', 'en_US'), 'en');
    assert.equal(L.resolveLanguage('auto', ''), 'en');
    assert.equal(L.resolveLanguage('', 'pt_BR'), 'pt_BR');

    assert.equal(L.resolveLanguage('pt_BR', 'en_US'), 'pt_BR');
    assert.equal(L.resolveLanguage('en', 'pt_BR'), 'en');
    assert.equal(L.resolveLanguage('ar', 'pt_BR'), 'ar');
});

test('pt_BR singular translations and placeholders work', () => {
    assert.equal(L.tr('pt_BR', 'Hide when nothing is happening', []), 'Ocultar quando não houver atividade');
    assert.equal(L.tr('pt_BR', 'Font size (px):', []), 'Tamanho da fonte (px):');
    assert.equal(L.tr('pt_BR', 'Island size (%):', []), 'Tamanho da ilha (%):');
    assert.equal(L.tr('pt_BR', 'Island transparency (%):', []), 'Transparência da ilha (%):');
    assert.equal(L.tr('pt_BR', 'Water %1 of %2 · Prayers %3 of 5', [3, 8, 2]), 'Água 3 de 8 · Orações 2 de 5');
});

test('pt_BR plural forms handle 1, -1, 0 and >1', () => {
    assert.equal(L.trp('pt_BR', '%1 minute', '%1 minutes', 1), '1 minuto');
    assert.equal(L.trp('pt_BR', '%1 minute', '%1 minutes', 0), '0 minutos');
    assert.equal(L.trp('pt_BR', '%1 minute', '%1 minutes', 5), '5 minutos');
    assert.equal(L.trp('pt_BR', '%1 day', '%1 days', -1), '-1 dia');
    assert.equal(L.trp('pt_BR', '%1 day', '%1 days', 2), '2 dias');
    assert.equal(L.trp('pt_BR', '%2 in %1 minute', '%2 in %1 minutes', 1, ['Fajr']), 'Fajr em 1 minuto');
    assert.equal(L.trp('pt_BR', '%2 in %1 minute', '%2 in %1 minutes', 10, ['Fajr']), 'Fajr em 10 minutos');
});

test('PT_BR and AR cover every key and preserve placeholders', () => {
    const placeholders = (s) => [...String(s).matchAll(/%\d+/g)].map((m) => m[0]).sort();

    for (const key of Object.keys(L.AR)) {
        assert.ok(Object.hasOwn(L.PT_BR, key), `Missing key in PT_BR: ${key}`);
        assert.deepEqual(placeholders(L.PT_BR[key]), placeholders(key), `Placeholder mismatch in PT_BR for: ${key}`);
        assert.deepEqual(placeholders(L.AR[key]), placeholders(key), `Placeholder mismatch in AR for: ${key}`);
    }
    for (const key of Object.keys(L.AR_PLURAL)) {
        assert.ok(Object.hasOwn(L.PT_BR_PLURAL, key), `Missing plural key in PT_BR_PLURAL: ${key}`);
        for (const form of L.PT_BR_PLURAL[key]) {
            assert.deepEqual(placeholders(form), placeholders(key), `Plural placeholder mismatch in PT_BR_PLURAL for: ${key}`);
        }
    }

    const qmlFiles = fs.readdirSync(ui).filter((f) => f.endsWith('.qml'));
    for (const file of qmlFiles) {
        const src = fs.readFileSync(path.join(ui, file), 'utf8');
        for (const m of src.matchAll(/\b(?:tr|t)\(\s*"((?:[^"\\]|\\.)*)"/g)) {
            const key = m[1].replace(/\\"/g, '"');
            assert.ok(Object.hasOwn(L.PT_BR, key), `${file}: missing PT_BR translation for "${key}"`);
            assert.ok(Object.hasOwn(L.AR, key), `${file}: missing AR translation for "${key}"`);
        }
        for (const m of src.matchAll(/\b(?:trp|tp)\(\s*"((?:[^"\\]|\\.)*)"/g)) {
            const key = m[1].replace(/\\"/g, '"');
            assert.ok(Object.hasOwn(L.PT_BR_PLURAL, key), `${file}: missing PT_BR_PLURAL translation for "${key}"`);
            assert.ok(Object.hasOwn(L.AR_PLURAL, key), `${file}: missing AR_PLURAL translation for "${key}"`);
        }
    }
});

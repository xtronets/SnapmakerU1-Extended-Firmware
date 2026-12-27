// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: Copyright (c) 2026 @xtronets
//
// Polish texts for the Firmware Config page. The page itself is not changed:
// this script swaps known English texts for Polish ones as they appear.
// Unknown texts, status values and command logs stay as they are.
(() => {
    const DICT = /*DICT*/{};
    const norm = s => s.replace(/\s+/g, ' ').trim();
    const WARNING = '⚠️ Warning: Changing settings will restart services and may interrupt printing.';

    // Texts the page builds from parts
    const PATTERNS = [
        [/^Change (.+) to "(.+)"\?$/s, (a, b) => `Zmienić „${tr(a)}” na „${tr(b)}”?`],
        [/^Update (.+)$/s, a => `Zmiana ustawienia: ${tr(a)}`],
        [/^Are you sure you want to run "(.+)"\?$/s, a => `Na pewno uruchomić „${tr(a)}”?`],
        [/^Service unavailable \(HTTP (\d+)\)$/, a => `Usługa niedostępna (HTTP ${a})`],
        [/^Error: (.+)$/s, a => `Błąd: ${tr(a)}`],
        [/^(.+):$/s, a => `${tr(a)}:`],
    ];

    function tr(text) {
        const key = norm(text);
        if (!key) return text;
        if (Object.hasOwn(DICT, key)) return DICT[key];
        if (key.endsWith(WARNING) && key !== WARNING) {
            const head = text.slice(0, text.lastIndexOf('⚠️')).trim();
            return `${tr(head)}\n\n${DICT[WARNING] || WARNING}`;
        }
        for (const [re, make] of PATTERNS) {
            const m = key.match(re);
            if (m) {
                const out = make(...m.slice(1));
                // A colon or an unknown part alone is no translation
                if (norm(out) !== key) return out;
            }
        }
        return text;
    }

    function skip(el) {
        if (!el || el.closest('script, style, #action-log')) return true;
        return !!el.closest('.info-value') && el.tagName !== 'STRONG';
    }

    function doText(node) {
        if (skip(node.parentElement)) return;
        const old = node.data;
        const out = tr(old);
        if (out === old) return;
        // Keep the spaces that separate the text from its neighbours
        node.data = old.match(/^\s*/)[0] + out + old.match(/\s*$/)[0];
    }

    function doTree(root) {
        if (root.nodeType === Node.TEXT_NODE) return doText(root);
        if (root.nodeType !== Node.ELEMENT_NODE) return;
        for (const el of [root, ...root.querySelectorAll('[placeholder]')]) doPlaceholder(el);
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        while (walker.nextNode()) doText(walker.currentNode);
    }

    function doPlaceholder(el) {
        const old = el.getAttribute('placeholder');
        const out = old && tr(old);
        if (out && out !== old) el.setAttribute('placeholder', out);
    }

    const observer = new MutationObserver(list => {
        for (const m of list) {
            if (m.type === 'characterData') doText(m.target);
            else if (m.type === 'attributes') doPlaceholder(m.target);
            else m.addedNodes.forEach(doTree);
        }
    });
    document.documentElement.lang = 'pl';
    document.querySelectorAll('.container, .modal-overlay').forEach(root => {
        doTree(root);
        observer.observe(root, {
            childList: true, subtree: true, characterData: true,
            attributes: true, attributeFilter: ['placeholder'],
        });
    });
})();

# -*- coding: utf-8 -*-
"""Play Console 「출시 노트」 상자를 `assets/release_notes.json`에서 만든다.

왜 — 판마다 바뀐 것을 **앱 안 공지사항**(더보기)에도 보여 주게 됐다
(2026-12-08 사용자 요청). 같은 글을 두 군데(앱 · Play 원고)에 손으로 쓰면
반드시 어긋나므로 원고는 JSON 하나로 두고, Play에 붙일 상자는 여기서 만든다.

쓰는 법:
    python tools/release_notes.py          이번 판(맨 위) 상자를 찍는다
    python tools/release_notes.py 1.3.0    그 판의 상자

언어마다 500자 제한(Play)을 넘으면 실패로 끝난다. `tools/check_listing.py`도
`listing.md`의 출시 노트 상자가 여기서 만든 것과 같은지 본다.
"""
import io
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, 'assets', 'release_notes.json')
LIMIT = 500
LANGS = (('ko-KR', 'ko'), ('en-US', 'en'))


def load():
    with io.open(SOURCE, encoding='utf-8') as f:
        return json.load(f)


def body(entry, lang):
    """한 언어의 출시 노트 본문 — Play에 들어가는 그대로."""
    t = entry[lang]
    lines = ['v%s — %s' % (entry['version'], t['title'])]
    for s in t['sections']:
        lines.append('')
        lines.append('%s %s' % (s['emoji'], s['name']))
        lines.extend('• ' + item for item in s['items'])
    return '\n'.join(lines)


def block(entry):
    """`<ko-KR>…</ko-KR>\\n<en-US>…</en-US>` — Play 출시 노트 칸에 상자째 붙인다."""
    return '\n'.join('<%s>\n%s\n</%s>' % (tag, body(entry, lang), tag)
                     for tag, lang in LANGS)


def main():
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
        sys.stderr.reconfigure(encoding='utf-8')
    notes = load()
    version = sys.argv[1] if len(sys.argv) > 1 else notes[0]['version']
    entry = next((n for n in notes if n['version'] == version), None)
    if entry is None:
        sys.stderr.write('그런 판이 없습니다: %s\n' % version)
        return 1
    print(block(entry))
    fails = 0
    for tag, lang in LANGS:
        n = len(body(entry, lang))
        over = n > LIMIT
        fails += over
        sys.stderr.write('%s %d / %d%s\n'
                         % (tag, n, LIMIT, '  ← 넘침' if over else ''))
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())

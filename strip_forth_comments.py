#!/usr/bin/env python3
r"""
Strip Forth comments from kernel/f64.f cleanly while respecting Forth tokens
and string literals (." ...", S" ...", Z" ...).

Rules:
  - Line comments: standalone `\` token (whitespace-delimited) skips to EOL.
  - Paren comments: standalone `(` token (not preceded by :, CHAR, ', ['],
    [COMPILE], POSTPONE) starts a nestable ( ... ) comment.
  - String literals: `."`, `S"`, `Z"` (when not preceded by a defining/quoting
    word) copy everything verbatim through the closing `"`, so `(`, `)`, `\`,
    and multiple spaces inside strings are never mangled.
"""

input_filename = './kernel/f64.f'

QUOTE_PREV = {':', 'CHAR', "'", "[']", '[COMPILE]', 'POSTPONE'}
STRING_OPS = {'."', 'S"', 'Z"'}


def strip_forth(lines):
    p_depth = 0
    out_lines = []

    for raw_line in lines:
        line = raw_line.rstrip('\r\n')
        i = 0
        n = len(line)
        parts = []
        prev_tok = ''

        while i < n:
            if p_depth > 0:
                ch = line[i]
                if ch == '(':
                    p_depth += 1
                elif ch == ')':
                    p_depth -= 1
                i += 1
                continue

            # Skip whitespace
            while i < n and line[i] in ' \t':
                i += 1
            if i >= n:
                break

            # Read next whitespace-delimited token
            start = i
            while i < n and line[i] not in ' \t':
                i += 1
            tok = line[start:i]

            # Standalone '\' starts a line comment
            if tok == '\\' and prev_tok not in QUOTE_PREV:
                break

            # Standalone '(' starts a nestable parenthesized comment
            if tok == '(' and prev_tok not in QUOTE_PREV:
                p_depth = 1
                continue

            # String literal operators: copy verbatim up to closing '"'
            if tok in STRING_OPS and prev_tok not in QUOTE_PREV:
                if i < n and line[i] == ' ':
                    # Find closing quote after the single delimiter space
                    str_start = i + 1
                    end_q = line.find('"', str_start)
                    if end_q != -1:
                        parts.append(tok + ' ' + line[str_start:end_q + 1])
                        i = end_q + 1
                        prev_tok = tok
                        continue

            parts.append(tok)
            prev_tok = tok

        if parts:
            out_lines.append(' '.join(parts))

    return out_lines


def main():
    with open(input_filename, mode='r', encoding='utf-8') as infile:
        for out_line in strip_forth(infile):
            print(out_line)


if __name__ == '__main__':
    main()

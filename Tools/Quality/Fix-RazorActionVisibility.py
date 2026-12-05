"""Convert unsupported button Visible attributes to Razor @if blocks.

Only MudButton and MudIconButton are changed. MudBadge, MudDialog, overlays
and application components have real visibility parameters and are retained.
Use --apply to write; the default prints the inventory without changing files.
"""
from pathlib import Path
import argparse
import re

ROOT = Path(__file__).resolve().parents[2]
BUTTONS = {'MudButton', 'MudIconButton'}

def quoted_end(source, start):
    # Razor expressions can contain C# quoted strings and > in lambdas.
    if source.startswith('@(', start + 1):
        depth, cursor = 1, start + 3
        while cursor < len(source) and depth:
            if source[cursor] in ('"', "'"):
                quote = source[cursor]
                cursor += 1
                while cursor < len(source):
                    if source[cursor] == '\\': cursor += 2; continue
                    if source[cursor] == quote: break
                    cursor += 1
            elif source[cursor] == '(': depth += 1
            elif source[cursor] == ')': depth -= 1
            cursor += 1
        if cursor < len(source) and source[cursor] == '"': return cursor + 1
        raise ValueError('Unclosed Razor expression')
    end = source.find('"', start + 1)
    if end < 0: raise ValueError('Unclosed attribute')
    return end + 1

def tags(source):
    for match in re.finditer(r'</?(MudButton|MudIconButton)\b', source):
        cursor = match.end()
        while cursor < len(source):
            if source[cursor] == '"': cursor = quoted_end(source, cursor)
            elif source[cursor] == '>':
                yield match.start(), cursor + 1, match.group(1), source[match.start()+1] == '/', source[cursor-1] == '/'
                break
            else: cursor += 1

def attribute_span(tag):
    cursor = 0
    while cursor < len(tag):
        match = re.match(r'\bVisible\s*=\s*"', tag[cursor:])
        if match:
            quote = cursor + match.end() - 1
            end = quoted_end(tag, quote)
            return cursor, end, tag[quote+1:end-1]
        if tag[cursor] == '"': cursor = quoted_end(tag, cursor)
        else: cursor += 1
    return None

def convert(source):
    tokens = list(tags(source))
    edits, count = [], 0
    for index, (start, end, name, closing, self_closing) in enumerate(tokens):
        if closing: continue
        attr = attribute_span(source[start:end])
        if not attr: continue
        left, right, expression = attr
        if expression.startswith('@'): expression = expression[1:]
        if not expression.startswith('('): expression = '(' + expression + ')'
        close_end = end
        if not self_closing:
            depth = 1
            for next_start, next_end, next_name, next_closing, next_self in tokens[index+1:]:
                if next_name != name: continue
                if next_closing: depth -= 1
                elif not next_self: depth += 1
                if depth == 0:
                    close_end = next_end
                    break
            if depth: raise ValueError('Missing closing ' + name)
        indent = source[source.rfind('\n',0,start)+1:start]
        if indent.strip(): indent = ''
        edits.extend([(start, start, '@if ' + expression + '\n' + indent + '{\n' + indent),
                      (start+left, start+right, ''),
                      (close_end, close_end, '\n' + indent + '}')])
        count += 1
    for start,end,replacement in sorted(edits, key=lambda edit:(edit[0],edit[1]), reverse=True):
        source = source[:start] + replacement + source[end:]
    if count:
        source = re.sub(r'(?m)^[ \t]+$', '', source)
    return source, count

def main():
    parser=argparse.ArgumentParser(); parser.add_argument('--apply',action='store_true')
    parser.add_argument('--check',action='store_true',help='Fail if unsupported visibility attributes remain')
    args=parser.parse_args(); total=0; files=0
    for path in sorted((ROOT/'FrontEnd/EG.Web').rglob('*.razor')):
        source=path.read_text(encoding='utf-8-sig')
        revised,count=convert(source)
        if count:
            print(f'{count:3} {path.relative_to(ROOT)}')
            total+=count; files+=1
            if args.apply:
                with path.open('w',encoding='utf-8',newline='') as stream: stream.write(revised)
    print(f'{total} actions across {files} files; apply={args.apply}')
    if args.check and total: raise SystemExit(1)

if __name__=='__main__': main()

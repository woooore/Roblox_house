"""src 안의 한글 문구("...")를 전부 찾음. 주석·warn 은 제외. 번역 검사(check_translations.py)에서 씀."""
import re
from pathlib import Path

HANGUL = re.compile("[가-힣]")


def strip_comments(text):
    """주석을 지우되 문자열 안의 -- 는 남김"""
    out, i, n = [], 0, len(text)
    while i < n:
        if text.startswith("--[[", i):
            end = text.find("]]", i)
            end = n if end < 0 else end + 2
            out.append("\n" * text.count("\n", i, end))
            i = end
        elif text.startswith("--", i):
            end = text.find("\n", i)
            i = n if end < 0 else end
        elif text[i] in "\"'`":
            quote, j = text[i], i + 1
            while j < n and text[j] != quote and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            out.append(text[i : j + 1])
            i = j + 1
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def find(root="src"):
    """{문구: [파일:줄, ...]}"""
    result = {}
    for path in sorted(Path(root).rglob("*.luau")):
        if "Languages" in path.parts:
            continue
        for number, line in enumerate(strip_comments(path.read_text(encoding="utf-8")).split("\n"), 1):
            if "warn(" in line:
                continue
            for match in re.finditer(r'"((?:[^"\\]|\\.)*)"', line):
                value = match.group(1)
                if HANGUL.search(value):
                    result.setdefault(value, []).append(f"{path.name}:{number}")
    return result


if __name__ == "__main__":
    for text, places in find().items():
        print(places[0], "\t", text)

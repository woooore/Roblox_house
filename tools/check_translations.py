"""번역 검사: 번역이 빠진 한글, 칸 수·{1} 번호가 틀린 줄, 다른 문장과 헷갈리는 문장을 찾음.
실행: python tools/check_translations.py   ("OK" 만 나오면 정상)"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import korean_strings

sys.stdout.reconfigure(encoding="utf-8")
IGNORE = {"꽥"}  # 이어 붙이는 재료. 완성된 문장(꽥!, 꽥꽥! …)이 번역표에 있음
SPEC = re.compile(r"%\d*([sd])")
LANGUAGES = ["en", "ja", "es", "pt", "id"]

rows, problems = {}, []
for name in ("Items", "Shop", "Messages"):
    for number, line in enumerate(Path(f"src/shared/Languages/{name}.luau").read_text(encoding="utf-8").split("\n"), 1):
        if not line.startswith("\t{"):
            continue
        cells = re.findall(r'"((?:[^"\\]|\\.)*)"', line)
        where = f"{name}:{number}"
        if len(cells) != 6 or not all(cells):
            problems.append(f"{where} 칸이 6개가 아님")
            continue
        if cells[0] in rows:
            problems.append(f"{where} 중복: {cells[0]}")
        rows[cells[0]] = cells[1:]
        expected = {str(i + 1) for i in range(len(SPEC.findall(cells[0])))}
        for language, cell in zip(LANGUAGES, cells[1:]):
            if set(re.findall(r"\{(\d)\}", cell)) != expected:
                problems.append(f"{where} {language} {{번호}} 가 안 맞음: {cell}")
            if korean_strings.HANGUL.search(cell):
                problems.append(f"{where} {language} 에 한글이 남음: {cell}")

used = korean_strings.find()
problems += [f"번역 없음 ({places[0]}): {text}" for text, places in used.items() if text not in rows and text not in IGNORE]
problems += [f"안 쓰는 번역: {text}" for text in rows if text not in used and "꽥" not in text]

# 완성된 문장이 자기 번역을 제대로 찾는지 (게임의 Languages/init.luau 와 같은 방법)
templates = []
for source in rows:
    if "%" in source:
        pattern = "".join(
            {"s": "(.*?)", "d": r"(-?\d+)"}.get(p[-1], "%") if re.fullmatch(r"%\d*[sd%]", p) else re.escape(p)
            for p in re.split(r"(%\d*[sd%])", source)
        )
        templates.append((len(re.sub(r"%\d*[sd]", "", source).encode()), re.compile(pattern, re.S), source))
templates.sort(key=lambda t: -t[0])
for _, _, source in templates:
    values = []

    def fill(match):
        if match.group(0) == "%%":
            return "%"
        values.append("12" if match.group(1) == "d" else f"Abc{len(values)}")
        return values[-1]

    text = re.sub(r"%%|%\d*([sd])", fill, source)
    for _, pattern, found in templates:
        match = pattern.fullmatch(text)
        if match:
            if found != source:
                problems.append(f"다른 문장으로 잘못 읽힘: {source} → {found}")
            elif list(match.groups()) != values and "%s%s" not in source and "%s도둑" not in source:
                problems.append(f"값이 잘못 나뉨: {source} → {match.groups()}")
            break

print("\n".join(problems) or f"OK (문구 {len(rows)}개 x {len(LANGUAGES)}개 언어)")
sys.exit(1 if problems else 0)

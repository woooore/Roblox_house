# 쇼츠 만들기

게임을 녹화하지 않고 코드로 3D 쇼츠(1080×1920)를 만든다. 지금은 8초 샘플 "이 옷장, 절대 열지 마세요"가 들어 있다.

필요한 것: Node, Python(numpy), ffmpeg, 크롬 또는 엣지, 윈도우 한국어 음성(Heami)

```powershell
npm install        # 처음 한 번
npm run voice      # voice.txt → 내레이션 음성
python audio.py    # 음성 + 배경음 + 효과음
npm run render     # out/sample.mp4 완성
```

- `scene.js` 장면·캐릭터·카메라·자막, `npm run still` 로 사진 몇 장만 뽑아 미리 볼 수 있다.
- `audio.py` 효과음은 전부 직접 합성한 소리라 저작권 걱정이 없다.
- 대사를 바꾸면 `scene.js` 의 `CAPS` 와 `audio.py` 의 시작 시각도 맞춰야 한다.
- 완성 영상은 `out/` 에 생기고 깃에는 올리지 않는다.

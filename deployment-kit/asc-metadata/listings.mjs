/**
 * App Store listing copy — EasyCut. Edit and run ./update-metadata.sh
 * Google Play reuses it (../play-metadata/listings.mjs); `playShort` is the
 * Play short description (≤ 80 chars), `playName` the Play title (≤ 30)
 * where it differs from the App Store name, `playVideo` the YouTube address of
 * the Play preview video (public or unlisted, embeddable, no ads).
 *
 * Limits: name / subtitle ≤ 30, promotionalText ≤ 170, keywords ≤ 100
 * (comma separated, no words already in name / subtitle), description ≤ 4000.
 */
export default {
  ko: {
    name: 'EasyCut - 쉬운 영상 편집·숏폼·쇼츠',
    subtitle: 'AI 자동 자막·여행 브이로그·동영상 만들기',
    promotionalText:
      '영상과 사진만 고르세요. AI 뚝딱이 좋은 장면을 골라 제목, 자막, 나레이션, 음악까지 넣어 한 번에 완성해요. 마음에 안 드는 곳만 고쳐서 바로 올리면 끝! 여행 영상 자막도 AI가 써 줘요. 처음이어도 쉬운 영상 편집 앱입니다.',
    // Play search finds only words in the listing: the Korean name has to be there.
    playName: '이지컷 EasyCut - AI 자막·영상 편집·쇼츠',
    playVideo: 'https://www.youtube.com/watch?v=d4rnU9S63LM',
    playShort: '영상만 고르면 AI가 완성. 자동 자막, 쇼츠·릴스·여행 브이로그 편집까지 쉽게',
    description: `
영상과 사진만 고르세요.
AI 뚝딱이 좋은 장면을 골라 제목, 자막, 나레이션, 음악까지 넣어 영상을 완성해요. 마음에 안 드는 곳만 고쳐서 바로 올리세요.

■ AI 뚝딱: 고르기만 하면 영상 완성
• AI가 영상을 보고 좋은 장면을 골라 3분 이내의 영상으로 이어 줘요
• 제목, 자막, AI 나레이션, 어울리는 음악, "철썩" 같은 의성어·의태어까지 한 번에
• "30초로 신나게, 강아지 위주로"처럼 원하는 느낌을 적을 수 있어요
• 완성된 뒤에는 자막도 음악도 장면도 자유롭게 고칠 수 있어요
• 첫 AI 뚝딱은 무료예요

■ AI 자동 자막, 두 가지 방법
여행하며 찍은 짧은 영상, 자막 넣기가 귀찮아서 못 올리고 있나요? 하나씩 넣지 말고 한 번에 만드세요.
• AI가 자막 써 주기: 말이 없는 영상도 AI가 화면을 보고 어울리는 자막을 써 줘요 (한 번에 최대 3분, 구간 선택 가능)
• 말소리 받아 적기: 영상 속 말소리나 녹음한 목소리를 듣고 타이밍에 맞춰 자막을 만들어요 (16개 언어, 자동 감지)

■ 여기가 어디였더라? AI가 알아봐요
• 여행 영상을 올리려는데 저 산 이름도, 장소도 기억나지 않을 때가 있죠
• AI가 영상만 보고 산, 유적지, 명소를 알아보고 자막에 이름까지 넣어 줘요 (잘 알려진 장소일수록 잘 알아봐요)

■ AI 목소리로 읽어 주기
• 자막이나 텍스트를 고르고 "음성으로"를 누르면 AI 목소리가 읽어 줘요

■ 내 마음대로 고치기
• "텍스트 편집·음성"에서 모든 자막의 문구와 스타일을 한 화면에서 수정
• 모든 자막의 위치와 스타일을 한 번에 변경
• 장면을 지우거나 순서를 바꿔도 자막과 음성이 자기 장면을 따라가요

■ 처음이어도 쉬운 편집
• 복잡한 메뉴 없이 꼭 필요한 기능만
• 타임라인에서 자르기·분할·순서 바꾸기
• 다양한 전환 효과
• 텍스트 효과와 움직이는 텍스트 템플릿, 스티커
• 배경 음악과 목소리 녹음
• 사진 콜라주와 비율 맞추기
• 세로(9:16) 쇼츠 비율로 내보내기

■ 업로드·공유
• 내 구글 계정으로 로그인해 유튜브 쇼츠로 바로 업로드
• 틱톡·인스타그램으로 공유
• 기기 앨범에 저장

■ 이런 분께 추천해요
• 찍어 둔 영상은 많은데 편집할 시간이 없는 분
• 여행 영상과 브이로그를 빨리 올리고 싶은 분
• 자막 넣기가 번거로웠던 분
• 다른 편집 앱이 복잡하고 어려웠던 분
• 쇼츠·릴스를 자주 올리는 크리에이터

■ 안내
• AI 기능을 사용할 때만 작게 줄인 화면, 영상의 소리, 읽어 줄 글이 서버를 거쳐 Google AI로 전달될 수 있으며 서버에 저장하지 않습니다
• AI가 만든 자막과 나레이션은 사실과 다를 수 있으니 올리기 전에 확인해 주세요
• 일부 기능은 광고 시청, 크레딧 또는 구독으로 이용할 수 있습니다
• 한국어 · English · 日本語 · 中文

개인정보 처리방침: https://easyclip.coinpang.org/privacy
이용약관: https://easyclip.coinpang.org/terms
`,
    keywords:
      '이지컷,편집기,비디오,동영상편집,컷편집,자르기,합치기,자막넣기,배경음악,음악넣기,전환,효과,템플릿,스티커,사진,릴스,자막생성,세로영상,배속,슬로우,콜라주,캡션,쇼츠편집,브이로그편집',
  },
  'en-US': {
    name: 'EasyCut - Easy Shorts Editor',
    subtitle: 'AI Auto Captions, Reels & Vlog',
    promotionalText:
      'Just pick your clips. AI Magic Edit finds the best scenes and adds a title, captions, voice-over and music in one go. Fix what you like, then post. Easy from day one.',
    playShort: 'Pick clips and AI adds a title, captions, voice and music. Easy video editor.',
    description: `
Just pick your videos and photos.
AI Magic Edit chooses the best scenes and finishes your video with a title, captions, narration and music. Fix only the parts you want to change, then post.

■ AI MAGIC EDIT: PICK CLIPS, GET A VIDEO
• AI watches your clips, picks the good scenes and joins them into a video of up to 3 minutes
• Title, captions, AI narration, matching music and sound words like "splash", all in one go
• Tell it what you want, such as "30 seconds, upbeat, focus on the dog"
• Change any caption, song or scene afterwards
• Your first AI Magic Edit is free

■ AI AUTO CAPTIONS, TWO WAYS
Still not posting your travel clips because captions are a chore? Stop adding them one by one.
• AI writes captions: no talking? AI looks at the picture and writes captions that fit (up to 3 minutes at a time, any part you pick)
• Speech to captions: AI listens to your clips or voice recordings and adds timed captions (16 languages, or auto-detect)

■ WHERE WAS THIS AGAIN? AI CAN TELL
• Ready to post a travel clip, but you can't recall the name of that mountain or town?
• AI recognizes mountains, landmarks and sights from the video alone and puts their names in the captions (well-known places work best)

■ READ ALOUD IN AN AI VOICE
• Select a caption or text, tap "Read aloud" and an AI voice speaks it

■ MAKE IT YOURS
• Text & voice: change the wording and style of every caption on one screen
• Move or restyle all captions at once
• Delete or reorder scenes, and captions and voice stay with their scene

■ EASY FROM DAY ONE
• No cluttered menus, only what you need
• Trim, split and reorder clips on a timeline
• A wide range of transitions
• Text effects, animated text templates and stickers
• Background music and voice recording
• Photo collages and canvas sizes
• Export vertical (9:16) Shorts

■ UPLOAD & SHARE
• Sign in with your own Google account and upload straight to YouTube Shorts
• Share to TikTok and Instagram
• Save to your photo library

■ GREAT FOR
• Anyone with lots of clips and no time to edit
• Travelers and vloggers who want to post quickly
• Anyone tired of typing captions by hand
• People who find other editors too complicated
• Creators who post Shorts and Reels often

■ NOTES
• Only when you use an AI feature, small pictures of your video, its sound and the text to be read may be sent through our server to Google AI. They are not stored on our server
• AI can get facts wrong, so please check captions and narration before you post
• Some features are available by watching an ad, with credits or with a subscription
• Korean, English, Japanese and Chinese

Privacy Policy: https://easyclip.coinpang.org/privacy
Terms of Use: https://easyclip.coinpang.org/terms
`,
    keywords:
      'video,subtitles,travel,maker,transition,effects,text,template,cut,trim,clip,music,voiceover,montage',
  },
  ja: {
    name: 'EasyCut - かんたんショート編集',
    subtitle: 'AI自動字幕・旅行Vlog・動画作成アプリ',
    promotionalText:
      '動画と写真を選ぶだけ。AIおまかせが良い場面を選び、タイトル・字幕・ナレーション・音楽まで入れて一度に仕上げます。直したい所だけ直して、すぐ投稿。旅行動画の字幕もAIが書きます。はじめてでもかんたんな動画編集アプリです。',
    playShort: '動画を選ぶだけで、AIがタイトル・字幕・ナレーション・音楽まで仕上げ。だれでも簡単な動画編集',
    description: `
動画と写真を選ぶだけ。
AIおまかせが良い場面を選び、タイトル、字幕、ナレーション、音楽まで入れて動画を仕上げます。気になる所だけ直して、すぐに投稿できます。

■ AIおまかせ：選ぶだけで動画が完成
• AIが映像を見て良い場面を選び、3分以内の動画につなげます
• タイトル、字幕、AIナレーション、合う音楽、「ザブーン」などの擬音語まで一度に
• 「30秒で楽しく、犬を中心に」のように希望を書けます
• 完成後は字幕も音楽もシーンも自由に直せます
• 最初のAIおまかせは無料です

■ AI自動字幕、2つの方法
旅先で撮った短い動画、字幕を入れるのが面倒で投稿できていませんか？一つずつ入れずに、まとめて作れます。
• AIが字幕を書く：話し声のない動画も、AIが映像を見てぴったりの字幕を書きます（一度に最大3分、範囲を選べます）
• 声を字幕にする：動画の話し声や録音した声を聞き取り、タイミングの合った字幕を作成（16言語、自動検出）

■ ここ、どこだっけ？AIが見つけます
• 旅行動画を投稿したいのに、あの山の名前も場所も思い出せないことはありませんか
• AIが映像だけで山・遺跡・名所を認識し、字幕に名前まで入れます（有名な場所ほど得意です）

■ AIの声で読み上げ
• 字幕やテキストを選んで「音声にする」を押すと、AIの声が読み上げます

■ 自分好みに直す
• 「テキスト編集・音声」ですべての字幕の文章とスタイルを1画面で修正
• すべての字幕の位置とスタイルをまとめて変更
• シーンを削除したり並べ替えたりしても、字幕と音声がそのシーンについていきます

■ はじめてでもかんたん
• 複雑なメニューはなく、必要な機能だけ
• タイムラインでカット・分割・並べ替え
• 豊富なトランジション
• テキスト効果、動くテキストテンプレート、ステッカー
• BGMと音声録音
• 写真のコラージュと比率合わせ
• 縦型（9:16）ショート比率で書き出し

■ 投稿・共有
• 自分のGoogleアカウントでログインしYouTubeショートに直接投稿
• TikTok・Instagramに共有
• 端末のアルバムに保存

■ こんな方におすすめ
• 撮った動画は多いのに、編集する時間がない方
• 旅行動画やVlogを早く投稿したい方
• 字幕入れが面倒だった方
• ほかの編集アプリが難しかった方

■ ご案内
• AI機能を使うときだけ、縮小した画像、動画の音声、読み上げる文章がサーバーを経由してGoogle AIに送信されることがあります。サーバーには保存しません
• AIが作った字幕やナレーションは事実と異なる場合があります。投稿前にご確認ください
• 一部の機能は広告視聴、クレジット、またはサブスクリプションで利用できます
• 한국어 · English · 日本語 · 中文

プライバシーポリシー: https://easyclip.coinpang.org/privacy
利用規約: https://easyclip.coinpang.org/terms
`,
    keywords:
      'ショーツ,リール,テロップ,動画編集,ビデオ,エディター,トランジション,カット,トリミング,分割,結合,エフェクト,文字入れ,テンプレート,写真,スライドショー,BGM,音楽,録音,縦動画',
  },
  'zh-Hans': {
    name: 'EasyCut - 轻松短视频剪辑',
    subtitle: 'AI自动字幕·旅行Vlog·视频制作',
    promotionalText:
      '只需选好视频和照片，AI 一键成片会挑选精彩画面，并加入标题、字幕、旁白和音乐，一次完成。只改你想改的地方，马上发布。旅行视频的字幕也能交给 AI 来写。第一次用也很简单的视频剪辑应用。',
    playShort: '选好视频，AI自动加上标题、字幕、旁白和音乐。人人都会的视频剪辑应用',
    description: `
只需选好视频和照片。
AI 一键成片会挑选精彩画面，加入标题、字幕、旁白和音乐，直接完成视频。只改你想改的地方，马上就能发布。

■ AI 一键成片：选好素材，自动成片
• AI 看过视频后挑出好画面，剪成 3 分钟以内的视频
• 标题、字幕、AI 旁白、合适的音乐，还有“哗啦”这样的拟声词，一次全部加好
• 可以写下你的要求，例如“30 秒，欢快一点，以狗狗为主”
• 完成后，字幕、音乐、画面都能自由修改
• 首次使用 AI 一键成片免费

■ AI 自动字幕，两种方式
旅行中拍的短视频，是不是因为加字幕太麻烦而一直没发？不用再一条条添加，一次就能生成。
• AI 写字幕：没人说话也可以，AI 会看画面写出合适的字幕（每次最多 3 分钟，可自选范围）
• 语音转字幕：识别视频中的说话声或录音，生成时间对齐的字幕（16 种语言，自动检测）

■ 这是哪里来着？AI 帮你认出来
• 想发旅行视频，却想不起那座山的名字，也忘了是什么地方？
• AI 只看视频就能认出山、古迹和景点，并把名字写进字幕（越知名的地点识别越准）

■ AI 语音朗读
• 选中字幕或文字，点按“转语音”，AI 语音就会朗读出来

■ 随心修改
• 在“文字编辑·语音”中一屏修改所有字幕的文案和样式
• 一次更改所有字幕的位置和样式
• 删除场景或调整顺序时，字幕和语音会跟随各自的场景

■ 第一次用也简单
• 没有复杂菜单，只有需要的功能
• 在时间轴上裁剪、分割、调整顺序
• 丰富的转场效果
• 文字效果、动态文字模板和贴纸
• 背景音乐和录音
• 照片拼图和画布比例
• 以竖屏（9:16）比例导出

■ 上传与分享
• 用自己的 Google 账号登录，直接上传到 YouTube Shorts
• 分享到 TikTok 和 Instagram
• 保存到相册

■ 适合这样的你
• 拍了很多视频，却没时间剪辑
• 想快点发布旅行视频和 Vlog
• 觉得加字幕太麻烦
• 觉得其他剪辑应用太复杂

■ 说明
• 仅在使用 AI 功能时，缩小的画面、视频的声音和要朗读的文字可能会通过服务器发送给 Google AI，不会保存在服务器上
• AI 制作的字幕和旁白可能与事实不符，发布前请核对
• 部分功能可通过观看广告、积分或订阅使用
• 한국어 · English · 日本語 · 中文

隐私政策: https://easyclip.coinpang.org/privacy
使用条款: https://easyclip.coinpang.org/terms
`,
    keywords:
      '视频编辑,编辑器,剪辑软件,剪视频,竖屏,裁剪,分割,合并,拼接,转场,特效,文字,加字幕,字幕生成,模板,贴纸,配乐,背景音乐,录音,配音,照片,图片,幻灯片,短片,影片',
  },
};

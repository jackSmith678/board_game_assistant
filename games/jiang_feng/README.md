# 三国·江烽

同桌 SDK 1.0 的原创三国题材卡牌游戏，支持 2～8 人同桌对局。房主可参战或仅主持。将 [未签名游戏包](../jiang_feng-1.0.0-unsigned.zip) 导入支持未签名包的房主端，建房后用同一局域网的浏览器扫码加入。

## 第一局

1. 从两位候选武将中选择一位，点「确认出阵」。4 人及以上开局会隐藏彼此阵营。
2. 每回合有两道军令。选手牌和高亮目标，点「出牌」。也可以选一张牌点「点烽」，消耗该牌和一道军令，每回合限一次。军令用完前可发动一次武将技，每局限用一次。
3. 「冲阵」命中可夺烽。「密探」可查明他人阵营。遇袭时有「格挡」或「伏弩」即可应战。点武将查看情报，点右上角书本查看牌谱。
4. 2～3 人各自为战，4～8 人分为赤羽、青岚两军，5 或 7 人另有一名孤舟。独行者需 4 烽，两军各需开局本军人数的三倍。集齐烽火或成为唯一存活阵营即胜。八轮后按存活阵营的集烽完成比例决胜，最高并列则和局。

## 测试与打包

从仓库根目录执行。归档中仅包含清单、服务脚本与自包含页面。

```sh
node --test test/jiang_feng.test.mjs
cd games/jiang_feng
zip -X -9 ../jiang_feng-1.0.0-unsigned.zip manifest.json server/main.js web/index.html
unzip -l ../jiang_feng-1.0.0-unsigned.zip
```

## 插画与生成提示词

以下三张图使用内置 ImageGen 生成，转换为 WebP 后作为 data URL 保存在 [web/index.html](web/index.html) 末尾的 `style#assets` 内。武将与手牌各用一张网格图，按从左到右、从上到下的顺序与 [server/main.js](server/main.js) 中的数组对应。

<details>
<summary>江面背景 · --river</summary>

Use case: stylized-concept. Asset: full bleed panoramic painted landscape background for an original historical tabletop game. Create wide horizontal 2:1 cinematic illustration of China's Yangtze river at the end of the Han dynasty. A large pale glowing sun sits in the center of a haze of honey gold mist above a broad rippling jade river. Steep mountain cliffs in receding layers of turquoise ink, tiny dark flocks of birds, ancient Chinese wooden sailing warships with sweeping red banners, and two tall ancient Chinese beacon towers with curved tiled roofs and vermilion fire on the opposing rocky cliffs on left and right. The towers and red banners frame the edges, with lots of quiet light luminous sky and sun-reflection water atmosphere in center. Dark near-black teal silhouettes of gnarled pines, rocks and reeds bottom corners. Beautiful immersive world. Striking painterly Chinese shan shui hand-painted ink on textured silk with ink wash edges, dramatic graphic shapes, layered depth, lavish malachite and azurite pigments, metallic gold glints and accents of cinnabar. The scene overall should be lush deep dark teal with warm golden light in the middle. No close people, no lettering, no calligraphy, no seal, no characters, no UI, no borders.

</details>

<details>
<summary>武将肖像 · --portraits</summary>

Use case: stylized-concept. Asset type: a square sprite atlas for an original Chinese historical card game.
Paint a PRECISE 4 column by 4 row grid of EXACTLY 16 DIFFERENT equal-sized full-bleed SQUARE avatar paintings of ancient Chinese generals and strategists of the late Han era. All faces centered and prominent inside their respective cells. No gutters, zero margins, no dividers, no frames, no text, no seals, no logos. Everyone an adult. Original character designs, unrelated to any existing game or film.
Art direction: masterful expressive traditional East Asian ink and mineral pigment painting, bold graphic silhouette, elegant gestural brush marks and windswept strands of hair. Vividly lit cinematic faces with strong features and personality, crisp at small size, not chibi or photorealistic. Extremely tight portrait headshots, heads fill the squares, eyes near center, only top of shoulders visible, plain abstract light contrasting textured ochre, jade, pale blue or vermilion ink-splash backgrounds. Unify the whole sheet stylistically.
Exactly four avatars per row in the following order left to right:
Top row: 1 shrewd middle aged man with pointed black beard, dark gold crown and deep red cloak; 2 powerful stern long-bearded man with emerald cloth head wrap and red cheeks; 3 youthful handsome silver-helmet knight with pale blue scarf; 4 female warrior in crimson with high black ponytail, gold hairpin.
Second row: 1 elegant thin bearded black-haired tactician in white folded cloth headdress and teal silk; 2 young male admiral in red armor flowing hair and a small gold hair crown; 3 rugged older white-bearded golden-helmet archer; 4 serene female inventor with auburn hair and jade ornaments, gold and teal robe.
Third row: 1 middle-aged leader with kind eyes, thin mustache and purple brocade; 2 fierce broad-faced warrior with huge curly beard and black headband; 3 lady with purple petals in black hair, lavender shawl; 4 grizzled scarred general with eyepatch and indigo armor.
Bottom row: 1 haughty young warrior wearing a bronze crown with red pheasant plumes; 2 scholarly old gray-haired physician, white eyebrows and sage robes; 3 red-bearded lord with green eyes and maroon headwear; 4 ambitious mature elegant man, tall black official hat, narrow eyes and silver temples.

</details>

<details>
<summary>手牌图案 · --cards</summary>

Use case: stylized-concept. Square sprite sheet of NINE original miniature card illustrations, in a mathematically regular 3x3 grid with nine equal SQUARE cells. Each cell is a separate painting, with one simple bold and distinct centered object silhouette that reads very clearly as a tiny icon. Full-bleed edge to edge. All cells share the SAME light warm antique ivory fibrous paper background and elegant minimal brush marks with bold black ink contours, Chinese traditional watercolor with concentrated mineral pigments, small ink splatters, high contrast. Beautiful masterfully painted treasure icons for an ancient Chinese river warfare strategy game. Each object must be complete within its cell, covering 75% of the cell. Absolutely NO letters, NO characters, NO text, no seals, no borders, no dividers, no frames, no margin between cells.
Top row, left to right: a gleaming ancient Chinese broad saber with red tassel slashing diagonally through a vermilion ink splash; a single sharp arrow blazing with orange flames flying diagonally up to the right; an enormous spiked black metal two-handed axe with red tied cloth.
Middle row left to right: a single round teal and silver ornate shield with bronze boss; a sturdy small wooden watchtower fort on a rock with turquoise pennant; a tied bunch of vivid green medicinal herbs and a white medicine flask.
Bottom row left to right: an open bamboo scroll bound with purple cords; a bulging burlap sack overflowing with golden rice; an elaborate set steel crossbow on an indigo ink splash. Keep all 9 cells equal, still lifes only, no people.

</details>

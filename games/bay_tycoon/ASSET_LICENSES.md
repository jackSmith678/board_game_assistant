# 海湾大富翁 2.0 素材记录

所有运行时素材均内嵌在 [web/index.html](web/index.html)，无外部下载地址或网络字体。没有使用第三方游戏、品牌或商业角色素材。

| 资源位置 | 用途 | 制作方式及使用说明 |
| --- | --- | --- |
| CSS `--bay` | 海湾主岛背景，WebP | 使用 OpenAI 内置图像生成工具按下方提示词生成并转码。适用生成服务的输出条款，未引入第三方素材包。 |
| CSS `--tiles` | 16 格透明 WebP 图集，包含 8 种建筑和 8 种特殊格图标 | 同上。 |
| `paths`、`face()`、`die()`、海面图案 | 工具栏、棋子与骰子 | 项目内编写的 SVG 和 CSS，随源码使用。 |
| `beep()` | 掷骰、移动、收付款、事件、升级、破产与胜利等反馈 | 项目内 Web Audio 实时合成，不含录音采样。 |
| `preview.webp` | 游戏页面预览 | 本地浏览器测试截图，仅供文档展示，不放入 ZIP。 |

生成的插画未按 CC0 或第三方素材许可发布。项目内未引入要求另行付费或署名的素材。商业发布时请按所用生成服务的条款和项目发行条件处理。

<details>
<summary>主岛生成提示词</summary>

Use case: stylized-concept. A single gorgeous polished 2D isometric illustration for the center of an original seaside city board game. Wide landscape 2:1 canvas. Entire image is a high angle aerial view of a tiny lush, incredibly charming island city surrounded by clear turquoise tropical ocean. NO sky, NO horizon. The island is a wide oval occupying about 71 percent width, 80 percent height, entirely within the frame, composition balanced left to right with ocean all around it. Island has a sandy golden beach, many round leafy green trees, stubby palm trees, a winding road with little cars, a cozy toy-like city with little clusters of white cottages with orange-red terracotta roofs, taller pastel blue glass art deco hotel towers as central skyline, a round red and white striped lighthouse on rocks on the left as a bold landmark, a colorful big ferris wheel on the right, a little wood pier and white sailboats in front. A few white puffy tiny clouds casting soft shadows on the edges over the water, seagulls, playful water sparkles, two or three tiny boats with curving white wakes. Bright fresh sunny morning, joyous summer vacation feeling. Exquisite cute chibi cartoon game art with chunky rounded silhouettes, clean fine warm colored ink outlines, subtle airbrushed gradients, beautifully crafted and very legible at small scale. Highly saturated aquamarine sea (mid-tone cyan turquoise #35c6de near all edges, delicate wavelets), fresh vivid mint and lime foliage, coral orange reds, warm yellows, creamy highlights, cool blue shadows. No text, no letters, no labels, no numbers, no game tiles or UI, no border, no watermark, no obstacle in foreground, no other islands. Just the island against the calm sea.

</details>

<details>
<summary>地块与建筑图集生成提示词</summary>

Use case: stylized-concept. Create a square TRANSPARENT sprite sheet of SIXTEEN colorful cutout game icons in a precise uniform 4 by 4 grid, four equal columns, four equal rows. Each object fits completely WITHIN its square, CENTERED inside its cell with 12 percent clear padding on all sides, never touching any other cell, each the same visual size. Transparent empty areas. No ground, no frames, no boxes, no tile bases, no shadows outside the object, no labels or letters, no people. Cheerful sunny summer seaside tycoon board game art. Cute 2D isometric cartoon, chunky chibi shapes, smooth dimensional painted shading, rich saturated colors, clear dark colored outlines, shiny highlights from upper left. The silhouettes must be simple and immediately readable at 40px. Separate isolated sprite objects, with absolutely consistent scale and viewing angle.
Top row, left to right: a little white cottage with fresh green pitched roof and a bush, a bigger two-story green-roof white villa with dormer, a small boutique with a coral-red striped awning, a tall salmon red and glass downtown office tower.
Second row: a small golden-yellow factory with sawtooth roof and a short brick chimney, a larger orange factory with two striped smokestacks and small gear on front, a small beach bungalow with rich violet roof and one palm, a luxury seaside resort hotel with purple mansard roofs.
Third row: a red triangular racing flag waving on a short silver pole, a tilted glossy blue card with one enormous white question mark, a shiny golden megaphone with a couple of sound bursts, a classical bank with white pillars and navy pediment with a gold coin.
Bottom row: orange striped little market stall with fruit, a little white passenger ferry with blue hull, a shiny gold trophy cup with a star, a red and white striped beach umbrella and empty blue deckchair.
All elements precisely aligned and centered in 16 equal invisible squares with transparent surrounding space.

</details>

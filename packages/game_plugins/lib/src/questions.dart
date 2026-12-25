typedef Question = ({String prompt, List<String> choices, int answer});

// Original short questions. The host randomizes both the draw and option order.
const questions = <Question>[
  (prompt: '三张桌子各有四条腿，搬走一张，还剩几条桌腿？', choices: ['4', '6', '8', '12'], answer: 2),
  (
    prompt: '小雨从一楼走到三楼用了 2 分钟。每层用时相同，走到六楼共需几分钟？',
    choices: ['3', '4', '5', '6'],
    answer: 2,
  ),
  (
    prompt: '一杯水喝掉一半，再喝掉剩下的一半，杯里还剩原来的多少？',
    choices: ['二分之一', '四分之一', '三分之一', '八分之一'],
    answer: 1,
  ),
  (
    prompt: '钟面正好三点，时针与分针的较小夹角是多少度？',
    choices: ['90', '60', '120', '30'],
    answer: 0,
  ),
  (prompt: '从星期五往后数三天是星期几？', choices: ['星期六', '星期日', '星期一', '星期二'], answer: 2),
  (prompt: '四个朋友两两握手一次，共握几次手？', choices: ['4', '6', '8', '12'], answer: 1),
  (
    prompt: '一根绳子不折叠，剪成长度相同的五段，需要剪几次？',
    choices: ['3', '5', '6', '4'],
    answer: 3,
  ),
  (
    prompt: '哪一个数既是 3 的倍数，也是 5 的倍数？',
    choices: ['9', '10', '15', '21'],
    answer: 2,
  ),
  (
    prompt: '一张正方形纸沿一条对角线剪开，得到两个什么形状？',
    choices: ['三角形', '梯形', '五边形', '正方形'],
    answer: 0,
  ),
  (
    prompt: '把 90 分钟换成小时和分钟，正确的是哪项？',
    choices: ['1 小时 9 分', '1 小时 30 分', '1 小时 40 分', '2 小时'],
    answer: 1,
  ),
  (
    prompt: '一列队伍中，小禾前面有两人，后面有五人。队伍一共几人？',
    choices: ['5', '6', '7', '8'],
    answer: 3,
  ),
  (
    prompt: '一盒有红、蓝两色的球。至少摸出几颗就一定有两颗同色？',
    choices: ['2', '3', '4', '5'],
    answer: 1,
  ),
  (
    prompt: '如果汉字“木”表示一棵树，下面哪个字由三个“木”组成？',
    choices: ['林', '本', '森', '术'],
    answer: 2,
  ),
  (
    prompt: '哪组字颠倒顺序后会从一种饮品变成一种奶牛的称呼？',
    choices: ['果汁', '牛奶', '豆浆', '绿茶'],
    answer: 1,
  ),
  (
    prompt: '从“春夏秋冬”中去掉第二个字，剩下的顺序是什么？',
    choices: ['春秋冬', '夏秋冬', '春夏冬', '春冬秋'],
    answer: 0,
  ),
  (prompt: '四个连续整数的和是 10，最大的那个数是多少？', choices: ['2', '3', '5', '4'], answer: 3),
  (prompt: '一个正方体有几个面？', choices: ['4', '6', '8', '12'], answer: 1),
  (prompt: '按红、黄、蓝循环排灯，第八盏是什么颜色？', choices: ['红', '蓝', '黄', '绿'], answer: 2),
  (
    prompt: '在水平地图上，朝北站立向右转 90 度，面朝哪个方向？',
    choices: ['南', '北', '西', '东'],
    answer: 3,
  ),
  (
    prompt: '冰块完全融化后，水从固态变成了什么状态？',
    choices: ['液态', '气态', '固态', '等离子态'],
    answer: 0,
  ),
];

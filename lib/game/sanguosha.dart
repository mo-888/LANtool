import 'dart:collection';
import 'dart:math';

import 'game_round.dart';

typedef _Step = void Function();

class _Card {
  const _Card(this.name, this.suit, this.rank);
  final String name, suit;
  final int rank;
  bool get red => suit == '♥' || suit == '♦';
  String get pip =>
      '$suit${['', 'A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'][rank]}';
  String get label => '$pip $name';
}

// 标准版 104 张，另含 EX 四张。卡牌在移动时保留唯一编号。
final _deck = <_Card>[
  for (final (name, suit, ranks) in [
    ('杀', '♠', [7, 8, 8, 9, 9, 10, 10]),
    ('杀', '♣', [2, 3, 4, 5, 6, 7, 8, 8, 9, 9, 10, 10, 11, 11]),
    ('杀', '♥', [10, 10, 11]),
    ('杀', '♦', [6, 7, 8, 9, 10, 13]),
    ('闪', '♥', [2, 2, 13]),
    ('闪', '♦', [2, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 11]),
    ('桃', '♥', [3, 4, 6, 7, 8, 9, 12]),
    ('桃', '♦', [12]),
    ('诸葛连弩', '♣', [1]),
    ('诸葛连弩', '♦', [1]),
    ('雌雄双股剑', '♠', [2]),
    ('青釭剑', '♠', [6]),
    ('青龙偃月刀', '♠', [5]),
    ('丈八蛇矛', '♠', [12]),
    ('贯石斧', '♦', [5]),
    ('方天画戟', '♦', [12]),
    ('麒麟弓', '♥', [5]),
    ('八卦阵', '♠', [2]),
    ('八卦阵', '♣', [2]),
    ('绝影', '♠', [5]),
    ('的卢', '♣', [5]),
    ('爪黄飞电', '♥', [13]),
    ('赤兔', '♥', [5]),
    ('大宛', '♠', [13]),
    ('紫骍', '♦', [13]),
    ('五谷丰登', '♥', [3, 4]),
    ('桃园结义', '♥', [1]),
    ('南蛮入侵', '♠', [7, 13]),
    ('南蛮入侵', '♣', [7]),
    ('万箭齐发', '♥', [1]),
    ('决斗', '♠', [1]),
    ('决斗', '♣', [1]),
    ('决斗', '♦', [1]),
    ('无中生有', '♥', [7, 8, 9, 11]),
    ('顺手牵羊', '♠', [3, 4, 11]),
    ('顺手牵羊', '♦', [3, 4]),
    ('过河拆桥', '♠', [3, 4, 12]),
    ('过河拆桥', '♣', [3, 4]),
    ('过河拆桥', '♥', [12]),
    ('借刀杀人', '♣', [12, 13]),
    ('无懈可击', '♠', [11]),
    ('无懈可击', '♣', [12, 13]),
    ('乐不思蜀', '♠', [6]),
    ('乐不思蜀', '♣', [6]),
    ('乐不思蜀', '♥', [6]),
    ('闪电', '♠', [1]),
    ('寒冰剑', '♠', [2]),
    ('仁王盾', '♣', [2]),
    ('闪电', '♥', [12]),
    ('无懈可击', '♦', [12]),
  ])
    for (final rank in ranks) _Card(name, suit, rank),
];

const _generals = <String, (String, int, String)>{
  '曹操': ('魏', 4, '奸雄、护驾'),
  '司马懿': ('魏', 3, '反馈、鬼才'),
  '夏侯惇': ('魏', 4, '刚烈'),
  '张辽': ('魏', 4, '突袭'),
  '许褚': ('魏', 4, '裸衣'),
  '郭嘉': ('魏', 3, '天妒、遗计'),
  '甄姬': ('魏', 3, '倾国、洛神'),
  '刘备': ('蜀', 4, '仁德、激将'),
  '关羽': ('蜀', 4, '武圣'),
  '张飞': ('蜀', 4, '咆哮'),
  '赵云': ('蜀', 4, '龙胆'),
  '马超': ('蜀', 4, '马术、铁骑'),
  '诸葛亮': ('蜀', 3, '观星、空城'),
  '黄月英': ('蜀', 3, '集智、奇才'),
  '孙权': ('吴', 4, '制衡、救援'),
  '甘宁': ('吴', 4, '奇袭'),
  '吕蒙': ('吴', 4, '克己'),
  '黄盖': ('吴', 4, '苦肉'),
  '周瑜': ('吴', 3, '英姿、反间'),
  '大乔': ('吴', 3, '国色、流离'),
  '陆逊': ('吴', 3, '谦逊、连营'),
  '孙尚香': ('吴', 3, '结姻、枭姬'),
  '华佗': ('群', 3, '急救、青囊'),
  '吕布': ('群', 4, '无双'),
  '貂蝉': ('群', 3, '离间、闭月'),
};
const _women = {'甄姬', '黄月英', '大乔', '孙尚香', '貂蝉'};
const _ranges = {
  '诸葛连弩': 1,
  '青釭剑': 2,
  '雌雄双股剑': 2,
  '寒冰剑': 2,
  '青龙偃月刀': 3,
  '丈八蛇矛': 3,
  '贯石斧': 3,
  '方天画戟': 4,
  '麒麟弓': 5,
};
String? _slot(String name) {
  if (_ranges.containsKey(name)) return '武器';
  return switch (name) {
    '八卦阵' || '仁王盾' => '防具',
    '绝影' || '的卢' || '爪黄飞电' => '+1马',
    '赤兔' || '大宛' || '紫骍' => '−1马',
    _ => null,
  };
}

class _Player {
  _Player(this.role);
  final String role;
  final hand = <int>[];
  final equip = <String, int>{};
  final delayed = <int, String>{};
  String? general;
  int hp = 0, max = 0;
  bool alive = true;
  bool isGeneral(String name) => alive && general == name;
  String? equipment(String slot) =>
      equip[slot] == null ? null : _deck[equip[slot]!].name;
  List<int> get owned => [...hand, ...equip.values];
}

class _Choice {
  const _Choice(this.label, this.run, {this.group, this.card});
  final String label;
  final String? group;
  final int? card;
  final _Step run;
}

class SanguoshaRound implements InteractiveRound {
  SanguoshaRound({required this.seats, Random? random})
    : _random = random ?? Random() {
    if (seats < 5 || seats > 8) throw RangeError.range(seats, 5, 8, 'seats');
    final loyal = seats >= 7 ? 2 : 1;
    final roles = [
      '主公',
      '内奸',
      ...List.filled(loyal, '忠臣'),
      ...List.filled(seats - loyal - 2, '反贼'),
    ]..shuffle(_random);
    _p = roles.map(_Player.new).toList();
    _lord = roles.indexOf('主公');
    _drawPile.addAll(List.generate(_deck.length, (i) => i)..shuffle(_random));
    final others =
        _generals.keys.where((k) => !['刘备', '曹操', '孙权'].contains(k)).toList()
          ..shuffle(_random);
    _chooseGeneral(_lord, ['曹操', '刘备', '孙权', ...others.take(2)]);
  }
  final int seats;
  final Random _random;
  late final List<_Player> _p;
  late final int _lord;
  final _drawPile = <int>[], _discard = <int>[], _log = <String>[];
  final _table = <int>{};
  final _queue = ListQueue<_Step>();
  final _used = <String>{};
  List<_Choice> _choices = [];
  int _turn = 0, _current = 0, _slashes = 0, _given = 0;
  bool _started = false, _skip = false, _usedSlash = false, _bare = false;
  String _stage = '选将';
  String? _privatePrompt;
  String? _result;
  String? _playedCard;
  int _playNumber = 0;
  @override
  String? effect;
  @override
  int? winner;
  @override
  RoundPhase get phase =>
      _result == null ? RoundPhase.playing : RoundPhase.finished;
  @override
  int get turn => _turn;
  @override
  List<int> hand(int seat) =>
      seat < 0 || seat >= seats ? [] : List.unmodifiable(_p[seat].hand);
  @override
  int handCount(int seat) => _p[seat].hand.length;
  @override
  List<int> get scores => [
    for (final p in _p)
      _result == null
          ? 0
          : _won(p)
          ? 1
          : -1,
  ];
  bool _won(_Player p) => switch (_result) {
    '主忠' => p.role == '主公' || p.role == '忠臣',
    '反贼' => p.role == '反贼',
    '内奸' => p.role == '内奸',
    _ => false,
  };
  List<int> _ring(int start) => [
    for (var i = 0; i < seats; i++)
      if (_p[(start + i) % seats].alive) (start + i) % seats,
  ];
  String _who(int i) => '${i + 1}号${_p[i].general ?? ''}';
  void _note(String s) {
    _log.add(s);
    if (_log.length > 28) _log.removeAt(0);
  }

  void _then(List<_Step> steps) {
    for (final step in steps.reversed) {
      _queue.addFirst(step);
    }
  }

  void _pump() {
    while (_choices.isEmpty && _queue.isNotEmpty && _result == null) {
      _queue.removeFirst()();
    }
  }

  void _ask(
    int seat,
    String stage,
    List<_Choice> choices, {
    String? privatePrompt,
  }) {
    if (choices.isEmpty) throw StateError('缺少行动 $stage');
    _turn = seat;
    _stage = stage;
    _privatePrompt = privatePrompt;
    _choices = choices;
  }

  @override
  void act(int seat, String action, Map<String, dynamic> arguments) {
    final index = arguments['index'];
    if (_result != null ||
        seat != _turn ||
        action != 'choose' ||
        index is! int ||
        index < 0 ||
        index >= _choices.length) {
      throw const GameRuleException('当前不能执行这个行动。');
    }
    final choice = _choices[index];
    _choices = [];
    effect = null;
    choice.run();
    _pump();
  }

  @override
  Map<String, dynamic> viewFor(int seat) => {
    'stage': seat == _turn ? _privatePrompt ?? _stage : _stage,
    'actor': _current,
    'result': _result,
    'drawCount': _drawPile.length,
    'discardCount': _discard.length,
    'playedCard': ?_playedCard,
    if (_playedCard != null) 'playNumber': _playNumber,
    'retired': [
      for (var i = 0; i < seats; i++)
        if (!_p[i].alive) i,
    ],
    'log': List.of(_log),
    'players': [
      for (var i = 0; i < seats; i++)
        {
          'role': i == seat || i == _lord || !_p[i].alive || _result != null
              ? _p[i].role
              : null,
          'general': _started || i == seat || i == _lord ? _p[i].general : null,
          'hp': _started ? _p[i].hp : null,
          'max': _started ? _p[i].max : null,
          'alive': _p[i].alive,
          'count': _p[i].hand.length,
          'equipment': [
            for (final e in _p[i].equip.entries)
              '${e.key} · ${_deck[e.value].label}',
          ],
          'delayed': [for (final name in _p[i].delayed.values) name],
          'skills': _started ? _generals[_p[i].general]?.$3 : null,
        },
    ],
    'cards': [
      for (final id in hand(seat))
        {
          'id': id,
          'name': _deck[id].name,
          'label': _deck[id].label,
          'pip': _deck[id].pip,
          'red': _deck[id].red,
        },
    ],
    'actions': [
      if (seat == _turn)
        for (var i = 0; i < _choices.length; i++)
          {
            'index': i,
            'label': _choices[i].label,
            'group': ?_choices[i].group,
            'card': ?_choices[i].card,
          },
    ],
  };
  void _chooseGeneral(int seat, List<String> options) {
    _ask(seat, '选将', [
      for (final name in options)
        _Choice(
          '$name · ${_generals[name]!.$2}体力 · ${_generals[name]!.$3}',
          () {
            final p = _p[seat];
            p.general = name;
            p.hp = p.max = _generals[name]!.$2 + (seat == _lord ? 1 : 0);
            if (seat == _lord) {
              _note('主公${_who(seat)}亮将');
              final pool = _generals.keys.where((k) => k != name).toList()
                ..shuffle(_random);
              _then([
                for (var i = 1; i < seats; i++)
                  () => _chooseGeneral(
                    (seat + i) % seats,
                    pool.sublist((i - 1) * 3, i * 3),
                  ),
                _start,
              ]);
            }
          },
        ),
    ]);
  }

  void _start() {
    _started = true;
    effect = 'deal';
    for (var i = 0; i < seats; i++) {
      _draw(i, 4);
    }
    _note('全员亮将，各摸四张起手牌');
    _startTurn(_lord);
  }

  int? _top() {
    if (_drawPile.isEmpty && _discard.isNotEmpty) {
      _drawPile.addAll(_discard..shuffle(_random));
      _discard.clear();
      effect ??= 'shuffle';
      _note('洗混弃牌堆');
    }
    return _drawPile.isEmpty ? null : _drawPile.removeLast();
  }

  void _draw(int seat, int n) {
    for (var i = 0; i < n; i++) {
      final id = _top();
      if (id != null) _p[seat].hand.add(id);
    }
  }

  void _remove(int seat, int id) {
    final p = _p[seat];
    if (p.hand.remove(id)) {
      if (p.hand.isEmpty && p.isGeneral('陆逊')) {
        _then([() => _optional(seat, '连营', '摸一张牌', () => _draw(seat, 1))]);
      }
    } else if (p.equip.containsValue(id)) {
      p.equip.removeWhere((k, v) => v == id);
      if (p.isGeneral('孙尚香')) {
        _then([() => _optional(seat, '枭姬', '摸两张牌', () => _draw(seat, 2))]);
      }
    } else if (p.delayed.remove(id) == null) {
      throw StateError('不存在的区域牌');
    }
  }

  void _throw(int seat, int id) {
    _remove(seat, id);
    _discard.add(id);
  }

  void _optional(int seat, String stage, String label, _Step yes) {
    if (!_p[seat].alive) return;
    _ask(seat, stage, [_Choice(label, yes), _Choice('跳过', () {})]);
  }

  void _recover(int seat, [int amount = 1]) {
    final p = _p[seat];
    if (p.alive && p.hp < p.max) {
      p.hp = min(p.max, p.hp + amount);
      _note('${_who(seat)}回复体力至 ${p.hp}');
    }
  }

  int _distance(int from, int to, {Iterable<int> spent = const []}) {
    final ring = _ring(from);
    final i = ring.indexOf(to);
    final p = _p[from], q = _p[to];
    return max(
      1,
      min(i, ring.length - i) +
          (q.equip.containsKey('+1马') ? 1 : 0) -
          (p.equip.containsKey('−1马') && !spent.contains(p.equip['−1马'])
              ? 1
              : 0) -
          (p.isGeneral('马超') ? 1 : 0),
    );
  }

  bool _canSlash(int from, int to, {Iterable<int> spent = const []}) =>
      from != to &&
      _p[to].alive &&
      !(_p[to].isGeneral('诸葛亮') && _p[to].hand.isEmpty) &&
      _distance(from, to, spent: spent) <=
          (spent.contains(_p[from].equip['武器'])
              ? 1
              : (_ranges[_p[from].equipment('武器')] ?? 1));
  void _startTurn(int seat) {
    _current = seat;
    _skip = false;
    _bare = false;
    _used.clear();
    _given = 0;
    _slashes = 0;
    _usedSlash = false;
    _note('${_who(seat)}的回合');
    final p = _p[seat];
    _then([
      if (p.isGeneral('甄姬')) () => _luoshen(seat),
      if (p.isGeneral('诸葛亮'))
        () => _optional(seat, '观星', '观看牌堆顶', () => _stargaze(seat)),
      for (final id in p.delayed.keys.toList().reversed)
        () => _delayed(seat, id),
      () => _drawPhase(seat),
      () => _playPhase(seat),
    ]);
  }

  void _stargaze(int seat) {
    final cards = [
      for (var i = 0; i < min(5, _ring(seat).length); i++) ?_top(),
    ];
    final top = <int>[], bottom = <int>[];
    void pick() {
      if (cards.isEmpty) {
        _drawPile.insertAll(0, bottom.reversed);
        _drawPile.addAll(top.reversed);
        return;
      }
      _ask(seat, '观星 · 依次安排牌序', [
        for (final id in cards)
          for (final above in [true, false])
            _Choice('${_deck[id].label} → ${above ? '牌顶' : '牌底'}', () {
              cards.remove(id);
              (above ? top : bottom).add(id);
              pick();
            }),
      ]);
    }

    pick();
  }

  void _luoshen(int seat) => _optional(
    seat,
    '洛神',
    '判定',
    () => _judge(seat, '洛神', (id) {
      if (!_deck[id].red && _table.remove(id)) {
        _p[seat].hand.add(id);
        _then([() => _luoshen(seat)]);
      }
    }),
  );
  void _judge(int seat, String reason, void Function(int) resolve) {
    var card = _top();
    if (card == null) return;
    _table.add(card);
    _note('$reason 判定 · ${_deck[card].label}');
    _then([
      for (final i in _ring(_current))
        if (_p[i].isGeneral('司马懿') && _p[i].hand.isNotEmpty)
          () {
            _ask(i, '鬼才 · $reason', [
              _Choice('不改判', () {}),
              for (final id in _p[i].hand)
                _Choice('改为 ${_deck[id].label}', () {
                  _remove(i, id);
                  _clearTable([card!]);
                  card = id;
                  _table.add(id);
                  _note('鬼才改判 · ${_deck[id].label}');
                }),
            ]);
          },
      () {
        final id = card!;
        _then([
          () => resolve(id),
          () => _clearTable([id]),
        ]);
        if (_p[seat].isGeneral('郭嘉')) {
          _optional(seat, '天妒', '获得判定牌', () {
            if (_table.remove(id)) _p[seat].hand.add(id);
          });
        }
      },
    ]);
  }

  void _clearTable(List<int> ids) {
    for (final id in ids) {
      if (_table.remove(id)) _discard.add(id);
    }
  }

  void _delayed(int seat, int id) {
    final p = _p[seat];
    final name = p.delayed[id];
    if (name == null || !p.alive) return;
    void passLightning() {
      final next = _ring(
        seat + 1,
      ).where((i) => !_p[i].delayed.containsValue('闪电')).firstOrNull;
      if (next != null && _table.remove(id)) _p[next].delayed[id] = '闪电';
    }

    p.delayed.remove(id);
    _table.add(id);
    _then([
      () => _counter(name, seat, () {
        _judge(seat, name, (judgment) {
          final c = _deck[judgment];
          if (name == '乐不思蜀') {
            if (c.suit != '♥') _skip = true;
          } else if (c.suit == '♠' && c.rank >= 2 && c.rank <= 9) {
            _damage(null, seat, 3, [id]);
          } else {
            passLightning();
          }
        });
      }, onCancelled: name == '闪电' ? passLightning : null),
      () => _clearTable([id]),
    ]);
  }

  void _drawPhase(int seat) {
    final p = _p[seat];
    if (!p.alive) return;
    final canSteal = _ring(
      seat + 1,
    ).where((i) => i != seat && _p[i].hand.isNotEmpty).toList();
    if (p.isGeneral('张辽') && canSteal.isNotEmpty) {
      _ask(seat, '摸牌阶段', [
        _Choice('摸两张牌', () => _draw(seat, 2)),
        for (final target in canSteal)
          _Choice('突袭 · ${_who(target)}', () {
            _stealHand(seat, target);
            if (canSteal.length > 1) {
              _ask(seat, '突袭 · 第二名角色', [
                _Choice('结束突袭', () {}),
                for (final other in canSteal.where((i) => i != target))
                  _Choice(_who(other), () => _stealHand(seat, other)),
              ]);
            }
          }),
      ]);
    } else if (p.isGeneral('许褚') || p.isGeneral('周瑜')) {
      _ask(seat, '摸牌阶段', [
        _Choice('摸两张牌', () => _draw(seat, 2)),
        if (p.isGeneral('许褚'))
          _Choice('裸衣 · 少摸一张，本回合杀或决斗伤害 +1', () {
            _bare = true;
            _draw(seat, 1);
          })
        else
          _Choice('英姿 · 摸三张牌', () => _draw(seat, 3)),
      ]);
    } else {
      _draw(seat, 2);
    }
  }

  void _stealHand(int source, int target) {
    final h = _p[target].hand;
    final id = h[_random.nextInt(h.length)];
    _remove(target, id);
    _p[source].hand.add(id);
  }

  void _end(int seat) {
    final p = _p[seat];
    void discard() {
      if (!p.alive || p.hand.length <= p.hp) return;
      _ask(seat, '弃牌阶段 · 还需弃 ${p.hand.length - p.hp} 张', [
        for (final id in p.hand)
          _Choice(_deck[id].label, () {
            _then([discard]);
            _throw(seat, id);
          }, card: id),
      ]);
    }

    _then([
      if (p.alive)
        () {
          if (p.isGeneral('吕蒙') && !_usedSlash && p.hand.length > p.hp) {
            _ask(seat, '克己', [
              _Choice('跳过弃牌阶段', () {}),
              _Choice('进入弃牌阶段', discard),
            ]);
          } else {
            discard();
          }
        },
      if (p.isGeneral('貂蝉'))
        () => _optional(seat, '闭月', '摸一张牌', () => _draw(seat, 1)),
      () => _startTurn(_ring(seat + 1).first),
    ]);
  }

  List<String> _forms(int seat, int id) {
    final p = _p[seat], c = _deck[id];
    return {
      if (p.hand.contains(id)) c.name,
      if (p.isGeneral('关羽') && c.red) '杀',
      if (p.isGeneral('赵云') && c.name == '闪') '杀',
      if (p.isGeneral('赵云') && c.name == '杀') '闪',
      if (p.isGeneral('甄姬') && !c.red && p.hand.contains(id)) '闪',
      if (p.isGeneral('甘宁') && !c.red) '过河拆桥',
      if (p.isGeneral('大乔') && c.suit == '♦') '乐不思蜀',
      if (p.isGeneral('华佗') && _current != seat && c.red) '桃',
    }.toList();
  }

  List<int> _targets(int s, String name, List<int> ids) {
    final p = _p[s];
    return [
      for (final t in _ring(s + 1))
        if (switch (name) {
          '杀' => _canSlash(s, t, spent: ids),
          '决斗' => t != s && !(_p[t].isGeneral('诸葛亮') && _p[t].hand.isEmpty),
          '乐不思蜀' =>
            t != s &&
                !_p[t].isGeneral('陆逊') &&
                !_p[t].delayed.containsValue(name),
          '过河拆桥' || '顺手牵羊' =>
            t != s &&
                (_p[t].owned.isNotEmpty || _p[t].delayed.isNotEmpty) &&
                (name != '顺手牵羊' ||
                    (!_p[t].isGeneral('陆逊') &&
                        (p.isGeneral('黄月英') ||
                            _distance(s, t, spent: ids) == 1))),
          '借刀杀人' =>
            t != s &&
                _p[t].equip.containsKey('武器') &&
                _ring(s).any((i) => _canSlash(t, i)),
          _ => false,
        })
          t,
    ];
  }

  bool _attackAllowed(int s, List<int> ids) =>
      _slashes == 0 ||
      _p[s].isGeneral('张飞') ||
      (_p[s].equipment('武器') == '诸葛连弩' && !ids.contains(_p[s].equip['武器']));
  void _playPhase(int s) {
    final p = _p[s];
    if (!p.alive || _skip) {
      _end(s);
      return;
    }
    final actions = <_Choice>[];
    for (final id in p.owned) {
      for (final name in _forms(s, id)) {
        final slot = _slot(name);
        if (slot != null ||
            ['无中生有', '南蛮入侵', '万箭齐发', '五谷丰登', '桃园结义'].contains(name) ||
            (name == '桃' && p.hp < p.max) ||
            (name == '闪电' && !p.delayed.containsValue(name))) {
          actions.add(
            _Choice(
              '使用$name',
              () => _use(s, name, [id], [s]),
              card: id,
              group: _deck[id].label,
            ),
          );
        } else if (name != '杀' || _attackAllowed(s, [id])) {
          final targets = _targets(s, name, [id]);
          if (targets.isNotEmpty) {
            actions.add(
              _Choice(
                '使用$name',
                () => _pickTarget(s, name, [id], targets),
                card: id,
                group: _deck[id].label,
              ),
            );
          }
        }
      }
    }
    if (p.equipment('武器') == '丈八蛇矛' &&
        p.hand.length >= 2 &&
        _attackAllowed(s, []) &&
        _targets(s, '杀', []).isNotEmpty) {
      actions.add(
        _Choice(
          '丈八蛇矛 · 两张手牌当杀',
          () => _selection(
            s,
            '丈八蛇矛',
            p.hand,
            2,
            2,
            (ids) => _pickTarget(s, '杀', ids, _targets(s, '杀', ids)),
            back: () => _playPhase(s),
          ),
        ),
      );
    }
    if (s == _lord &&
        p.isGeneral('刘备') &&
        !_used.contains('激将') &&
        _attackAllowed(s, []) &&
        _targets(s, '杀', []).isNotEmpty &&
        _allies(s, '蜀').isNotEmpty) {
      actions.add(
        _Choice(
          '激将 · 请蜀将出杀',
          () => _ask(s, '激将 · 选择目标', [
            _Choice('返回', () => _playPhase(s)),
            for (final t in _targets(s, '杀', []))
              _Choice(_who(t), () {
                _then([() => _playPhase(s)]);
                _assist(
                  s,
                  '蜀',
                  '杀',
                  (ids) {
                    _slashes++;
                    _usedSlash = true;
                    _then([() => _slash(s, t, ids), () => _clearTable(ids)]);
                  },
                  () {
                    _used.add('激将');
                  },
                );
              }),
          ]),
        ),
      );
    }
    _skills(s, actions);
    actions.add(_Choice('结束出牌', () => _end(s)));
    _ask(s, '出牌阶段', actions);
  }

  void _pickTarget(int s, String name, List<int> ids, List<int> targets) {
    void commit(List<int> list) {
      if (name != '借刀杀人') {
        _use(s, name, ids, list);
        return;
      }
      final holder = list.first;
      _ask(s, '借刀杀人 · 指定杀的目标', [
        _Choice('返回', () => _playPhase(s)),
        for (final t in _ring(holder + 1))
          if (_canSlash(holder, t))
            _Choice(_who(t), () => _use(s, name, ids, [holder, t])),
      ]);
    }

    if (name == '杀' &&
        _p[s].equipment('武器') == '方天画戟' &&
        _p[s].hand.length == 1 &&
        ids.contains(_p[s].hand.single)) {
      _selection(
        s,
        '方天画戟 · 选择一至三名目标',
        targets,
        1,
        3,
        commit,
        back: () => _playPhase(s),
        label: _who,
      );
    } else {
      _ask(s, '$name · 选择目标', [
        _Choice('返回', () => _playPhase(s)),
        for (final t in targets) _Choice(_who(t), () => commit([t])),
      ]);
    }
  }

  void _selection(
    int s,
    String stage,
    List<int> available,
    int minCount,
    int maxCount,
    void Function(List<int>) done, {
    _Step? back,
    String Function(int)? label,
  }) {
    final selected = <int>[];
    void pick() {
      _ask(s, '$stage · 已选 ${selected.length}', [
        if (back != null) _Choice('返回', back),
        if (selected.length >= minCount)
          _Choice('确认', () => done(List.of(selected))),
        for (final id in available.where((id) => !selected.contains(id)))
          _Choice(label?.call(id) ?? _deck[id].label, () {
            selected.add(id);
            if (selected.length == maxCount) {
              done(List.of(selected));
            } else {
              pick();
            }
          }),
      ]);
    }

    pick();
  }

  void _spend(int s, List<int> ids) {
    for (final id in ids) {
      _remove(s, id);
      _table.add(id);
    }
  }

  void _showPlayed(String name) {
    _playedCard = name;
    _playNumber++;
    effect ??= 'play';
  }

  void _use(int s, String name, List<int> ids, List<int> targets) {
    final p = _p[s];
    final slot = _slot(name);
    _then([() => _playPhase(s)]);
    _used.remove('激将');
    _showPlayed(name);
    _note(
      '${_who(s)}使用$name${targets.length == 1 && targets.first != s ? ' → ${_who(targets.first)}' : ''}',
    );
    if (slot != null) {
      final old = p.equip[slot];
      _remove(s, ids.single);
      if (old != null) _throw(s, old);
      p.equip[slot] = ids.single;
      return;
    }
    _then([() => _clearTable(ids)]);
    if (name == '杀') {
      _slashes++;
      _usedSlash = true;
      _then([
        for (final t in _ring(s + 1).where(targets.contains))
          () => _slash(s, t, ids),
      ]);
    } else if (name == '桃') {
      _recover(s);
    } else if (name == '乐不思蜀' || name == '闪电') {
      _then([
        () {
          if (_table.remove(ids.single)) {
            _p[targets.first].delayed[ids.single] = name;
          }
        },
      ]);
    } else {
      final pool = <int>[];
      final affected = switch (name) {
        '五谷丰登' || '桃园结义' => _ring(s),
        '万箭齐发' || '南蛮入侵' => _ring(s + 1).where((i) => i != s).toList(),
        _ => [targets.first],
      };
      _then([
        if (p.isGeneral('黄月英'))
          () => _optional(s, '集智', '摸一张牌', () => _draw(s, 1)),
        if (name == '五谷丰登')
          () {
            for (final _ in affected) {
              final id = _top();
              if (id != null) {
                pool.add(id);
                _table.add(id);
              }
            }
            _note('五谷丰登 · ${pool.map((i) => _deck[i].label).join('、')}');
          },
        for (final t in affected)
          () {
            if (!_p[t].alive || (name == '桃园结义' && _p[t].hp >= _p[t].max)) {
              return;
            }
            _counter(name, t, () {
              switch (name) {
                case '无中生有':
                  _draw(t, 2);
                case '桃园结义':
                  _recover(t);
                case '五谷丰登':
                  if (pool.isNotEmpty) {
                    _ask(t, '五谷丰登 · 选牌', [
                      for (final id in pool)
                        _Choice(_deck[id].label, () {
                          pool.remove(id);
                          _table.remove(id);
                          _p[t].hand.add(id);
                        }),
                    ]);
                  }
                case '万箭齐发' || '南蛮入侵':
                  _respond(
                    t,
                    name == '万箭齐发' ? '闪' : '杀',
                    name,
                    () {},
                    () => _damage(s, t, 1, ids),
                  );
                case '决斗':
                  _duel(s, t, ids);
                case '借刀杀人':
                  _attackResponse(t, targets.last, '借刀杀人', () {
                    final weapon = _p[t].equip['武器'];
                    if (weapon != null) {
                      _remove(t, weapon);
                      _p[s].hand.add(weapon);
                    }
                  });
                case '顺手牵羊' || '过河拆桥':
                  _takeFrom(s, t, name, take: name == '顺手牵羊', delayed: true);
              }
            });
          },
        if (name == '五谷丰登') () => _clearTable(pool),
      ]);
    }
    _spend(s, ids);
  }

  void _takeFrom(
    int s,
    int t,
    String stage, {
    bool take = false,
    bool delayed = false,
  }) {
    final p = _p[t];
    void transfer(int id) {
      _remove(t, id);
      if (take) {
        _p[s].hand.add(id);
      } else {
        _discard.add(id);
        _note('$stage 弃置${_deck[id].label}');
      }
    }

    final choices = [
      if (p.hand.isNotEmpty)
        _Choice(
          '随机一张手牌',
          () => transfer(p.hand[_random.nextInt(p.hand.length)]),
        ),
      for (final id in p.equip.values)
        _Choice(_deck[id].label, () => transfer(id)),
      if (delayed)
        for (final e in p.delayed.entries)
          _Choice('判定区 · ${e.value}', () => transfer(e.key)),
    ];
    if (choices.isNotEmpty) _ask(s, stage, choices);
  }

  void _counter(String name, int target, _Step resolve, {_Step? onCancelled}) {
    var cancelled = false;
    void offer(List<int> order) {
      while (order.isNotEmpty) {
        final i = order.removeAt(0);
        final ids = _p[i].hand.where((id) => _deck[id].name == '无懈可击').toList();
        if (_p[i].hand.isEmpty) continue;
        _ask(i, '无懈可击 · $name → ${_who(target)}${cancelled ? '（当前已抵消）' : ''}', [
          _Choice('过', () => offer(order)),
          for (final id in ids)
            _Choice('打出 ${_deck[id].label}', () {
              _then([() => offer(_ring(_current))]);
              if (_p[i].isGeneral('黄月英')) {
                _then([() => _optional(i, '集智', '摸一张牌', () => _draw(i, 1))]);
              }
              _throw(i, id);
              cancelled = !cancelled;
              _showPlayed('无懈可击');
              _note('${_who(i)}使用无懈可击');
            }),
        ]);
        return;
      }
      if (cancelled) {
        onCancelled?.call();
      } else {
        resolve();
      }
    }

    offer(_ring(_current));
  }

  List<int> _allies(int s, String side) => _ring(
    s + 1,
  ).where((i) => i != s && _generals[_p[i].general]?.$1 == side).toList();
  void _assist(
    int s,
    String side,
    String type,
    void Function(List<int>) success,
    _Step failed,
  ) {
    final allies = _allies(s, side);
    void next() {
      if (allies.isEmpty) {
        failed();
        return;
      }
      final i = allies.removeAt(0);
      _respond(
        i,
        type,
        type == '闪' ? '护驾' : '激将',
        () {},
        next,
        withCards: success,
        allowLord: false,
      );
    }

    next();
  }

  void _respond(
    int s,
    String type,
    String stage,
    _Step success,
    _Step fail, {
    bool noArmor = false,
    bool allowLord = true,
    void Function(List<int>)? withCards,
  }) {
    final p = _p[s];
    void resolve(List<int> ids) {
      if (withCards != null) {
        withCards(ids);
      } else {
        _then([success, () => _clearTable(ids)]);
      }
    }

    void play(List<int> ids) {
      if (s == _current && type == '杀') _usedSlash = true;
      _showPlayed(type);
      _note('${_who(s)}打出$type');
      resolve(ids);
      _spend(s, ids);
    }

    final actions = [
      for (final id in p.owned)
        if (_forms(s, id).contains(type))
          _Choice('打出 ${_deck[id].label}（$type）', () => play([id]), card: id),
      if (type == '杀' && p.equipment('武器') == '丈八蛇矛' && p.hand.length >= 2)
        _Choice(
          '丈八蛇矛 · 两张手牌当杀',
          () => _selection(s, '丈八蛇矛', p.hand, 2, 2, play),
        ),
      if (type == '闪' && !noArmor && p.equipment('防具') == '八卦阵')
        _Choice(
          '八卦阵 · 判红为闪',
          () => _judge(s, '八卦阵', (id) {
            if (_deck[id].red) {
              resolve([]);
            } else {
              _respond(
                s,
                type,
                stage,
                success,
                fail,
                noArmor: true,
                allowLord: allowLord,
                withCards: withCards,
              );
            }
          }),
        ),
      if (allowLord &&
          s == _lord &&
          (type == '杀' && p.isGeneral('刘备') ||
              type == '闪' && p.isGeneral('曹操')) &&
          _allies(s, type == '杀' ? '蜀' : '魏').isNotEmpty)
        _Choice(
          type == '杀' ? '激将' : '护驾',
          () => _assist(
            s,
            type == '杀' ? '蜀' : '魏',
            type,
            resolve,
            () => _respond(
              s,
              type,
              stage,
              success,
              fail,
              noArmor: noArmor,
              allowLord: false,
              withCards: withCards,
            ),
          ),
        ),
      _Choice('放弃响应', fail),
    ];
    _ask(s, '$stage · 请出$type', actions);
  }

  void _attackResponse(int s, int t, String stage, _Step fail) => _respond(
    s,
    '杀',
    stage,
    () {},
    fail,
    withCards: (ids) {
      _then([() => _slash(s, t, ids), () => _clearTable(ids)]);
    },
  );
  void _duel(int other, int responder, List<int> ids) {
    void loop(int a, int b) {
      final times = _p[a].isGeneral('吕布') ? 2 : 1;
      void demand(int left) {
        _respond(
          b,
          '杀',
          '决斗',
          () => left > 1 ? demand(left - 1) : loop(b, a),
          () => _damage(a, b, 1 + (_bare && a == _current ? 1 : 0), ids),
        );
      }

      demand(times);
    }

    loop(other, responder);
  }

  void _slash(int s, int t, List<int> ids, {bool redirected = false}) {
    if (!_p[t].alive) return;
    final p = _p[s], q = _p[t], weapon = _p[s].equipment('武器');
    if (!redirected && q.isGeneral('大乔')) {
      final costs = q.owned
          .where(
            (id) => _ring(t + 1).any(
              (j) =>
                  j != s &&
                  _canSlash(t, j, spent: [id]) &&
                  !(_p[j].isGeneral('诸葛亮') && _p[j].hand.isEmpty),
            ),
          )
          .toList();
      if (costs.isNotEmpty) {
        _ask(t, '流离', [
          _Choice('放弃流离', () => _slash(s, t, ids, redirected: true)),
          for (final id in costs)
            _Choice(
              '弃 ${_deck[id].label}',
              () => _ask(t, '流离 · 选择角色', [
                for (final other in _ring(t + 1))
                  if (other != s && _canSlash(t, other, spent: [id]))
                    _Choice(_who(other), () {
                      _then([() => _slash(s, other, ids, redirected: true)]);
                      _throw(t, id);
                    }),
              ]),
            ),
        ]);
        return;
      }
    }
    if (q.equipment('防具') == '仁王盾' &&
        weapon != '青釭剑' &&
        ids.isNotEmpty &&
        ids.every((i) => !_deck[i].red)) {
      _note('仁王盾抵消黑杀');
      return;
    }
    void damageHit() {
      final mounts = [
        for (final slot in ['+1马', '−1马']) ?q.equip[slot],
      ];
      _then([() => _damage(s, t, 1 + (_bare && s == _current ? 1 : 0), ids)]);
      if (weapon == '麒麟弓' && mounts.isNotEmpty) {
        _ask(s, '麒麟弓', [
          _Choice('跳过', () {}),
          for (final id in mounts)
            _Choice('弃 ${_deck[id].label}', () => _throw(t, id)),
        ]);
      }
    }

    void hit() {
      if (weapon == '寒冰剑' && q.owned.isNotEmpty) {
        _ask(s, '寒冰剑', [
          _Choice('造成伤害', damageHit),
          _Choice(
            '防止伤害并弃置目标两张牌',
            () => _then([
              for (var n = 0; n < 2; n++) () => _takeFrom(s, t, '寒冰剑'),
            ]),
          ),
        ]);
      } else {
        damageHit();
      }
    }

    void dodge() {
      if (weapon == '青龙偃月刀' && _canSlash(s, t)) {
        _attackResponse(s, t, '青龙偃月刀', () {});
      } else if (weapon == '贯石斧') {
        final costs = p.owned.where((id) => id != p.equip['武器']).toList();
        if (costs.length >= 2) {
          _optional(
            s,
            '贯石斧',
            '弃两张牌强制命中',
            () => _selection(s, '贯石斧', costs, 2, 2, (ids) {
              _then([hit]);
              for (final id in ids) {
                _throw(s, id);
              }
            }),
          );
        }
      }
    }

    void demand(int left) {
      _respond(
        t,
        '闪',
        '杀 · 来自${_who(s)}',
        () => left > 1 ? demand(left - 1) : dodge(),
        hit,
        noArmor: weapon == '青釭剑',
      );
    }

    void defend() => demand(p.isGeneral('吕布') ? 2 : 1);
    _then([
      if (weapon == '雌雄双股剑' &&
          _women.contains(p.general) != _women.contains(q.general))
        () => _optional(s, '雌雄双股剑', '发动', () {
          _ask(t, '雌雄双股剑', [
            _Choice('令使用者摸一张牌', () => _draw(s, 1)),
            for (final id in q.hand)
              _Choice('弃 ${_deck[id].label}', () => _throw(t, id)),
          ]);
        }),
      () {
        if (p.isGeneral('马超')) {
          _ask(s, '铁骑', [
            _Choice('直接出杀', defend),
            _Choice(
              '判定 · 红色不能出闪',
              () => _judge(s, '铁骑', (id) => _deck[id].red ? hit() : defend()),
            ),
          ]);
        } else {
          defend();
        }
      },
    ]);
  }

  void _damage(int? source, int target, int amount, List<int> ids) {
    final p = _p[target];
    if (!p.alive) return;
    p.hp -= amount;
    effect = 'damage';
    _note('${_who(target)}受到 $amount 点伤害，体力 ${p.hp}');
    _then([
      if (p.hp <= 0) () => _rescue(source, target),
      () {
        if (!p.alive) return;
        _then([
          if (p.isGeneral('曹操') && ids.isNotEmpty && ids.every(_table.contains))
            () => _optional(target, '奸雄', '获得造成伤害的牌', () {
              for (final id in ids) {
                if (_table.remove(id)) p.hand.add(id);
              }
            }),
          if (p.isGeneral('司马懿') &&
              source != null &&
              _p[source].alive &&
              _p[source].owned.isNotEmpty)
            () => _optional(
              target,
              '反馈',
              '获得伤害来源的一张牌',
              () => _takeFrom(target, source, '反馈', take: true),
            ),
          if (p.isGeneral('夏侯惇') && source != null && _p[source].alive)
            () => _optional(
              target,
              '刚烈',
              '进行判定',
              () => _judge(target, '刚烈', (id) {
                if (_deck[id].suit == '♥') return;
                _ask(source, '刚烈', [
                  _Choice('受到 1 点伤害', () => _damage(target, source, 1, [])),
                  if (_p[source].hand.length >= 2)
                    _Choice(
                      '弃两张手牌',
                      () => _selection(source, '刚烈', _p[source].hand, 2, 2, (
                        ids,
                      ) {
                        for (final id in ids) {
                          _throw(source, id);
                        }
                      }),
                    ),
                ]);
              }),
            ),
          if (p.isGeneral('郭嘉'))
            for (var n = 0; n < amount; n++)
              () => _optional(target, '遗计', '观看牌堆顶两张并分配', () {
                final cards = [for (var i = 0; i < 2; i++) ?_top()];
                _then([
                  for (final id in cards)
                    () => _ask(target, '遗计 · 分配牌', [
                      for (final t in _ring(target))
                        _Choice(_who(t), () => _p[t].hand.add(id)),
                    ], privatePrompt: '遗计 · 分配${_deck[id].label}'),
                ]);
              }),
        ]);
      },
    ]);
  }

  void _rescue(int? source, int target) {
    final q = _p[target];
    final order = _ring(_current);
    void next(int n) {
      if (q.hp > 0) return;
      if (n == order.length) {
        _death(source, target);
        return;
      }
      final s = order[n];
      final ids = [
        for (final id in _p[s].owned)
          if (_forms(s, id).contains('桃')) id,
      ];
      _ask(s, '濒死 · ${_who(target)}需要 ${1 - q.hp} 张桃', [
        for (final id in ids)
          _Choice('救援 · ${_deck[id].label}', () {
            final bonus =
                q.isGeneral('孙权') &&
                target == _lord &&
                target != s &&
                _generals[_p[s].general]?.$1 == '吴';
            _then([() => next(n)]);
            _throw(s, id);
            _recover(target, bonus ? 2 : 1);
          }),
        _Choice('放弃救援', () => next(n + 1)),
      ]);
    }

    next(0);
  }

  void _death(int? source, int t) {
    final p = _p[t];
    p.alive = false;
    _note('${_who(t)}阵亡 · ${p.role}');
    for (final id in [...p.owned, ...p.delayed.keys]) {
      _throw(t, id);
    }
    final alive = _ring(_current);
    if (t == _lord) {
      _result = alive.length == 1 && _p[alive.single].role == '内奸'
          ? '内奸'
          : '反贼';
    } else if (alive.every((i) => _p[i].role == '主公' || _p[i].role == '忠臣')) {
      _result = '主忠';
    }
    if (_result != null) {
      _stage = '胜负已定';
      _privatePrompt = null;
      _choices = [];
      _queue.clear();
      winner = [
        for (var i = 0; i < seats; i++)
          if (_won(_p[i])) i,
      ].first;
      _note('$_result获胜');
      return;
    }
    if (source != null && _p[source].alive) {
      if (p.role == '反贼') {
        _draw(source, 3);
        _note('${_who(source)}击杀反贼，摸三张牌');
      }
      if (p.role == '忠臣' && source == _lord) {
        for (final id in _p[source].owned) {
          _throw(source, id);
        }
        _note('主公击杀忠臣，弃置全部手牌与装备');
      }
    }
  }

  void _skills(int s, List<_Choice> actions) {
    final p = _p[s];
    final others = _ring(s + 1).where((i) => i != s);
    void skill(String title, _Step run) {
      actions.add(_Choice(title, run, group: '武将技能'));
    }

    void again() {
      _then([() => _playPhase(s)]);
    }

    void target(
      String title,
      Iterable<int> candidates,
      void Function(int) take,
    ) {
      _ask(s, title, [
        _Choice('返回', () => _playPhase(s)),
        for (final i in candidates) _Choice(_who(i), () => take(i)),
      ]);
    }

    if (p.isGeneral('黄盖')) {
      skill('苦肉 · 失去 1 体力并摸两张', () {
        again();
        p.hp--;
        _note('${_who(s)}发动苦肉');
        _then([
          if (p.hp <= 0) () => _rescue(null, s),
          () {
            if (p.alive) _draw(s, 2);
          },
        ]);
      });
    }
    if (p.isGeneral('刘备') && p.hand.isNotEmpty) {
      skill(
        '仁德 · 赠予手牌',
        () => target('仁德 · 选择角色', others, (t) {
          _selection(s, '仁德', p.hand, 1, p.hand.length, (ids) {
            again();
            for (final id in ids) {
              _remove(s, id);
              _p[t].hand.add(id);
            }
            if (_given < 2 && _given + ids.length >= 2) _recover(s);
            _given += ids.length;
          }, back: () => _playPhase(s));
        }),
      );
    }
    if (p.isGeneral('孙权') && !_used.contains('制衡') && p.owned.isNotEmpty) {
      skill(
        '制衡 · 弃牌并摸等量牌',
        () => _selection(s, '制衡', p.owned, 1, p.owned.length, (ids) {
          again();
          _used.add('制衡');
          for (final id in ids) {
            _throw(s, id);
          }
          _draw(s, ids.length);
        }, back: () => _playPhase(s)),
      );
    }
    final wounded = _ring(s).where((i) => _p[i].hp < _p[i].max).toList();
    if (p.isGeneral('华佗') &&
        !_used.contains('青囊') &&
        p.hand.isNotEmpty &&
        wounded.isNotEmpty) {
      skill(
        '青囊 · 弃一张手牌回复体力',
        () => target('青囊 · 选择角色', wounded, (t) {
          _selection(s, '青囊', p.hand, 1, 1, (ids) {
            again();
            _used.add('青囊');
            _throw(s, ids.single);
            _recover(t);
          }, back: () => _playPhase(s));
        }),
      );
    }
    final men = others.where((i) => !_women.contains(_p[i].general)).toList();
    if (p.isGeneral('孙尚香') &&
        !_used.contains('结姻') &&
        p.hand.length >= 2 &&
        men.any(wounded.contains)) {
      skill(
        '结姻 · 弃两张手牌共同回复体力',
        () => target('结姻 · 选择受伤男性', men.where(wounded.contains), (t) {
          _selection(s, '结姻', p.hand, 2, 2, (ids) {
            again();
            _used.add('结姻');
            for (final id in ids) {
              _throw(s, id);
            }
            _recover(s);
            _recover(t);
          }, back: () => _playPhase(s));
        }),
      );
    }
    if (p.isGeneral('周瑜') && !_used.contains('反间') && p.hand.isNotEmpty) {
      skill(
        '反间 · 令一名角色猜花色',
        () => target('反间 · 选择角色', others, (t) {
          _ask(t, '反间 · 声明花色', [
            for (final suit in ['♠', '♥', '♣', '♦'])
              _Choice(suit, () {
                again();
                _used.add('反间');
                final id = p.hand[_random.nextInt(p.hand.length)];
                _remove(s, id);
                _p[t].hand.add(id);
                _note('反间 · $suit，展示${_deck[id].label}');
                if (_deck[id].suit != suit) _damage(s, t, 1, []);
              }),
          ]);
        }),
      );
    }
    if (p.isGeneral('貂蝉') &&
        !_used.contains('离间') &&
        p.owned.isNotEmpty &&
        men.length >= 2) {
      skill(
        '离间 · 两名男性决斗',
        () => target(
          '离间 · 选择决斗使用者',
          men.where(
            (i) => men.any(
              (j) => i != j && !(_p[j].isGeneral('诸葛亮') && _p[j].hand.isEmpty),
            ),
          ),
          (a) {
            target(
              '离间 · 选择决斗目标',
              men.where(
                (j) =>
                    j != a && !(_p[j].isGeneral('诸葛亮') && _p[j].hand.isEmpty),
              ),
              (b) {
                _selection(s, '离间 · 弃一张牌', p.owned, 1, 1, (ids) {
                  again();
                  _used.add('离间');
                  _then([() => _duel(a, b, [])]);
                  _throw(s, ids.single);
                }, back: () => _playPhase(s));
              },
            );
          },
        ),
      );
    }
  }
}

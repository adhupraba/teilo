import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Tone classes for category tiles, group tiles and avatars.
enum TeiloTone {
  /// Neutral panel2 code tone.
  code,

  /// Signal tint tone.
  sig,

  /// Paper tint tone.
  paper,

  /// Acid tint tone.
  acid,

  /// Rose tint tone.
  rose,

  /// Dim group/avatar tone.
  dim,
}

/// One fixed expense category: two-letter [code], [tone] and Lucide [icon].
class TeiloCategory {
  /// Creates a category entry.
  const new({required this.code, required this.tone, required this.icon});

  /// Two-letter category code shown on the code tile.
  final String code;

  /// Tone class used for the tile tint and border.
  final TeiloTone tone;

  /// Lucide glyph for the category.
  final IconData icon;
}

/// Kern Glass iconography tokens: curated group glyphs, fixed categories and
/// avatar tones.
abstract final class TeiloIcons {
  /// Ordered keys of the curated group glyph set.
  static const List<String> groupGlyphKeys = <String>[
    'plane',
    'home',
    'food',
    'gift',
    'mountain',
    'briefcase',
    'heart',
    'sparkles',
  ];

  /// Curated group glyph map resolved from Lucide constants.
  static const Map<String, IconData> groupGlyphs = <String, IconData>{
    'plane': LucideIcons.plane,
    'home': LucideIcons.house,
    'food': LucideIcons.utensils,
    'gift': LucideIcons.gift,
    'mountain': LucideIcons.mountain,
    'briefcase': LucideIcons.briefcase,
    'heart': LucideIcons.heart,
    'sparkles': LucideIcons.sparkles,
  };

  /// Fixed category code to tone map for the 12 categories.
  static const Map<String, TeiloTone> categoryTones = <String, TeiloTone>{
    'GN': TeiloTone.code,
    'FD': TeiloTone.sig,
    'GR': TeiloTone.paper,
    'TR': TeiloTone.acid,
    'LD': TeiloTone.code,
    'EN': TeiloTone.rose,
    'SH': TeiloTone.paper,
    'UT': TeiloTone.acid,
    'HE': TeiloTone.rose,
    'TV': TeiloTone.sig,
    'FE': TeiloTone.rose,
    'OT': TeiloTone.code,
  };

  /// Fixed category entries in display order.
  static const List<TeiloCategory> categories = <TeiloCategory>[
    TeiloCategory(
      code: 'GN',
      tone: TeiloTone.code,
      icon: LucideIcons.circleEllipsis,
    ),
    TeiloCategory(code: 'FD', tone: TeiloTone.sig, icon: LucideIcons.utensils),
    TeiloCategory(
      code: 'GR',
      tone: TeiloTone.paper,
      icon: LucideIcons.shoppingBasket,
    ),
    TeiloCategory(
      code: 'TR',
      tone: TeiloTone.acid,
      icon: LucideIcons.trainFront,
    ),
    TeiloCategory(code: 'LD', tone: TeiloTone.code, icon: LucideIcons.bed),
    TeiloCategory(code: 'EN', tone: TeiloTone.rose, icon: LucideIcons.ticket),
    TeiloCategory(
      code: 'SH',
      tone: TeiloTone.paper,
      icon: LucideIcons.shoppingBag,
    ),
    TeiloCategory(code: 'UT', tone: TeiloTone.acid, icon: LucideIcons.bolt),
    TeiloCategory(code: 'HE', tone: TeiloTone.rose, icon: LucideIcons.heart),
    TeiloCategory(code: 'TV', tone: TeiloTone.sig, icon: LucideIcons.plane),
    TeiloCategory(code: 'FE', tone: TeiloTone.rose, icon: LucideIcons.receipt),
    TeiloCategory(code: 'OT', tone: TeiloTone.code, icon: LucideIcons.ellipsis),
  ];

  /// Five deterministic avatar tones in selection order.
  static const List<TeiloTone> avatarTones = <TeiloTone>[
    TeiloTone.sig,
    TeiloTone.paper,
    TeiloTone.acid,
    TeiloTone.rose,
    TeiloTone.dim,
  ];
}

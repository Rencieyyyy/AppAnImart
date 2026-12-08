/// The marketplace taxonomy shared by listing creation and Explore.
///
/// Lived in `seller.dart` as a private field until Explore needed to browse
/// by it too. Sellers pick from these lists when publishing, so the strings
/// here are exactly what lands in `listings.category` / `listings.subcategory`
/// — changing one means migrating existing rows.
library;

import 'package:flutter/material.dart';

/// Categories in the order they're shown, without the 'All' pseudo-entry.
const List<String> kLivestockCategories = [
  'Crops and Vegetables',
  'Fruits',
  'Poultry',
  'Small Livestock',
  'Large Livestock',
  'Aquaculture Products',
  'Seeds, Seedlings & Planting Materials',
  'Feeds & Animal Nutrition',
  'Fertilizers & Crop Protection',
  'YFC & Value Added Products',
  'Farm Fresh & Natural Products',
];

/// What a seller can pick as their shop's main category: every marketplace
/// category plus a catch-all for shops that sell across several.
const List<String> kShopCategories = [...kLivestockCategories, 'Mixed / All'];

/// Maps a stored `users.shop_category` onto [kShopCategories].
///
/// Older shops were saved under the retired list (Livestock, Aquaculture,
/// Ornamental Fish, Hatching & Breeding Products…). Names with a clear
/// successor are renamed; anything else comes back empty so the seller is
/// asked to pick again instead of seeing a category that no longer exists.
String normalizeShopCategory(String raw) {
  const renamed = {
    'Aquatics': 'Aquaculture Products',
    'Aquaculture': 'Aquaculture Products',
    'Ornamental Fish': 'Aquaculture Products',
  };
  final value = renamed[raw] ?? raw;
  return kShopCategories.contains(value) ? value : '';
}

/// Types offered once a category is picked, kept in alphabetical order.
const Map<String, List<String>> kLivestockSubcategories = {
  'Poultry': [
    'Chicken',
    'Dove',
    'Duck',
    'Gamefowl',
    'Goose',
    'Guinea Fowl',
    'Ostrich',
    'Peacock',
    'Pigeon',
    'Quail',
    'Turkey',
  ],
  'Large Livestock': [
    'Cattle',
    'Goat',
    'Horse',
    'Pig',
    'Sheep',
    'Water Buffalo',
  ],
  'Small Livestock': ['Guinea Pig', 'Hamster', 'Hedgehog', 'Rabbit'],
  'Aquaculture Products': [
    'Angelfish',
    'Aquarium Shrimp',
    'Aquarium snails',
    'Arowana',
    'Betta',
    'Carp',
    'Catfish (Hito)',
    'Cichlids',
    'Clam',
    'Discus',
    'Dragon Fish',
    'Eel',
    'Flowerhorn',
    'Goldfish',
    'Gourami',
    'Guppy',
    'Koi',
    'Lobster',
    'Milkfish (Bangus)',
    'Molly',
    'Mud Crab (Alimango)',
    'Mudfish',
    'Mussel',
    'Oscar',
    'Oyster',
    'Platy',
    'Pleco',
    'Prawn',
    'Sea Cucumber',
    'Seaweed Seedlings',
    'Shrimp',
    'Stingray',
    'Swordtail',
    'Tetra',
    'Tilapia',
  ],
};

/// Icon that stands in for a category on picker rows and browse tiles.
Widget livestockCategoryIcon(
  String category, {
  required Color color,
  double size = 20,
}) {
  if (category == 'Large Livestock' || category == 'Small Livestock') {
    return CustomPaint(
      size: Size.square(size),
      painter: _HoofPrintPainter(color),
    );
  }

  final icon = switch (category) {
    'All' => Icons.grid_view,
    'Crops and Vegetables' => Icons.grass,
    'Fruits' => Icons.spa,
    'Poultry' => Icons.egg_alt,
    'Aquaculture Products' => Icons.set_meal,
    'Seeds, Seedlings & Planting Materials' => Icons.eco,
    'Feeds & Animal Nutrition' => Icons.restaurant,
    'Fertilizers & Crop Protection' => Icons.science,
    'YFC & Value Added Products' => Icons.inventory_2,
    'Farm Fresh & Natural Products' => Icons.local_florist,
    _ => Icons.pets,
  };
  return Icon(icon, color: color, size: size);
}

class _HoofPrintPainter extends CustomPainter {
  const _HoofPrintPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas
      ..save()
      ..scale(scale);
    final paint = Paint()..color = color;
    final leftHalf = Path()
      ..moveTo(48, 18)
      ..cubicTo(37, 12, 23, 17, 16, 29)
      ..cubicTo(9, 41, 13, 61, 22, 72)
      ..cubicTo(29, 81, 41, 83, 47, 75)
      ..cubicTo(51, 68, 49, 56, 49, 44)
      ..cubicTo(49, 33, 53, 23, 48, 18)
      ..close();
    final rightHalf = Path()
      ..moveTo(52, 18)
      ..cubicTo(63, 12, 77, 17, 84, 29)
      ..cubicTo(91, 41, 87, 61, 78, 72)
      ..cubicTo(71, 81, 59, 83, 53, 75)
      ..cubicTo(49, 68, 51, 56, 51, 44)
      ..cubicTo(51, 33, 47, 23, 52, 18)
      ..close();
    canvas
      ..drawPath(leftHalf, paint)
      ..drawPath(rightHalf, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_HoofPrintPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Bundled artwork for a category or type, when one ships with the app.
///
/// Only a handful exist so far; everything else falls back to a real photo
/// from a listing in that bucket (see Explore's browse tiles). Add a file to
/// `images/` and a line here to give another one fixed artwork.
String? livestockAsset(String name) {
  const assets = <String, String>{
    'Poultry': 'images/whitehen.png',
    'Chicken': 'images/chicken.png',
    'Duck': 'images/duck.png',
    'Turkey': 'images/turkey.png',
  };
  return assets[name];
}

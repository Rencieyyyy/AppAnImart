/// Listings a seller set aside with "Edit later" on the Create Listing form.
///
/// Drafts are kept on this device only (SharedPreferences, one key per
/// signed-in user), photos included as base64 so they reopen exactly as they
/// were left. Nothing is sent to Supabase until the seller publishes.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart'; // exposes `supabase`

class DraftPhoto {
  final Uint8List bytes;
  final String name;
  const DraftPhoto(this.bytes, this.name);

  Map<String, dynamic> toJson() => {'name': name, 'data': base64Encode(bytes)};

  factory DraftPhoto.fromJson(Map<String, dynamic> j) => DraftPhoto(
    base64Decode(j['data'] as String),
    (j['name'] as String?) ?? 'photo.jpg',
  );
}

class ListingDraft {
  final String id;
  final DateTime savedAt;
  final String title;
  final String price;
  final String description;
  final String breed;
  final String age;
  final String weight;
  final String weightUnit;
  final String stock;
  final String? category;
  final String? subcategory;
  final String? condition;
  final String? location;
  final List<DraftPhoto> photos;

  const ListingDraft({
    required this.id,
    required this.savedAt,
    this.title = '',
    this.price = '',
    this.description = '',
    this.breed = '',
    this.age = '',
    this.weight = '',
    this.weightUnit = 'kg',
    this.stock = '',
    this.category,
    this.subcategory,
    this.condition,
    this.location,
    this.photos = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'savedAt': savedAt.toIso8601String(),
    'title': title,
    'price': price,
    'description': description,
    'breed': breed,
    'age': age,
    'weight': weight,
    'weightUnit': weightUnit,
    'stock': stock,
    'category': category,
    'subcategory': subcategory,
    'condition': condition,
    'location': location,
    'photos': [for (final p in photos) p.toJson()],
  };

  factory ListingDraft.fromJson(Map<String, dynamic> j) => ListingDraft(
    id: j['id'] as String,
    savedAt: DateTime.tryParse('${j['savedAt']}') ?? DateTime.now(),
    title: (j['title'] as String?) ?? '',
    price: (j['price'] as String?) ?? '',
    description: (j['description'] as String?) ?? '',
    breed: (j['breed'] as String?) ?? '',
    age: (j['age'] as String?) ?? '',
    weight: (j['weight'] as String?) ?? '',
    weightUnit: (j['weightUnit'] as String?) ?? 'kg',
    stock: (j['stock'] as String?) ?? '',
    category: j['category'] as String?,
    subcategory: j['subcategory'] as String?,
    condition: j['condition'] as String?,
    location: j['location'] as String?,
    photos: [
      for (final p in (j['photos'] as List? ?? const []))
        DraftPhoto.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
  );
}

class ListingDraftStore {
  ListingDraftStore._();

  static String? get _key {
    final uid = supabase.auth.currentUser?.id;
    return uid == null ? null : 'listing_drafts_$uid';
  }

  /// The signed-in user's drafts, most recently saved first.
  static Future<List<ListingDraft>> load() async {
    final key = _key;
    if (key == null) return const [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const [];
      final drafts = [
        for (final d in (jsonDecode(raw) as List))
          ListingDraft.fromJson(Map<String, dynamic>.from(d as Map)),
      ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
      return drafts;
    } catch (e) {
      debugPrint('Load listing drafts failed: $e');
      return const [];
    }
  }

  /// Adds [draft], or replaces the saved draft with the same id.
  static Future<void> save(ListingDraft draft) async {
    final drafts = [...await load()]..removeWhere((d) => d.id == draft.id);
    await _write([draft, ...drafts]);
  }

  static Future<void> delete(String id) async {
    final drafts = [...await load()]..removeWhere((d) => d.id == id);
    await _write(drafts);
  }

  static Future<void> _write(List<ListingDraft> drafts) async {
    final key = _key;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (drafts.isEmpty) {
      await prefs.remove(key);
      return;
    }
    final ok = await prefs.setString(
      key,
      jsonEncode([for (final d in drafts) d.toJson()]),
    );
    if (!ok) throw StateError('Could not write listing drafts');
  }
}

import 'services/listing_drafts.dart';
import 'services/livestock_categories.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ani_mart/product_detail.dart';
import 'cloudinary_function.dart';
import 'current_user.dart';
import 'friendly_error.dart';
import 'main.dart';
import 'profile.dart';
import 'services/location_service.dart';
import 'services/subscription_service.dart';
import 'widgets/city_picker.dart';
import 'widgets/top_message.dart';

/// A photo chosen by the user, kept as in-memory bytes so it works on every
/// platform including Flutter Web (where `dart:io` File is unavailable).
class _PickedImage {
  final Uint8List bytes;
  final String name;
  const _PickedImage(this.bytes, this.name);
}

/// What the seller chose when leaving a listing they've started.
enum _LeaveChoice { editLater, keepEditing, discard }

class SellerPage extends StatefulWidget {
  /// Which tab to open on: 0 = My Listings, 1 = Create Listing, 2 = Saved.
  const SellerPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<SellerPage> createState() => _SellerPageState();
}

class _SellerPageState extends State<SellerPage> {
  late int _selectedTab = widget.initialTab;

  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descController = TextEditingController();
  final _breedController = TextEditingController();
  final _ageController = TextEditingController();
  final _weightController = TextEditingController();
  final _stockController = TextEditingController();
  String? _selectedCategory;
  String? _selectedSubcategory;
  String? _selectedCondition;
  String _sellingMethod = 'Walk-in';
  String _weightUnit = 'kg'; // 'g', 'kg' or 'lbs'

  /// Location for the listing being created. Defaults to the user's profile
  /// location; the Edit button lets them pick a different one per post.
  String? _listingLocation;

  final List<_PickedImage> _pickedImages = [];
  final ImagePicker _imagePicker = ImagePicker();
  bool _uploading = false;

  // Signed-in user's name + avatar (loaded from the `users` table).
  String _userName = '';
  String _avatarUrl = '';

  /// Categories and their types come from the shared taxonomy so Explore's
  /// category board and this form can never drift apart.
  final List<String> _categories = kLivestockCategories;
  static const Map<String, List<String>> _subcategories =
      kLivestockSubcategories;
  static const Set<String> _animalCategories = {
    'Poultry',
    'Small Livestock',
    'Large Livestock',
    'Aquaculture Products',
  };
  bool get _requiresAnimalDetails =>
      _animalCategories.contains(_selectedCategory);

  final List<String> _conditions = ['Good', 'Excellent', 'Fair'];

  // Listings owned by the signed-in user, loaded from the `listings` table.
  final List<Map<String, dynamic>> _myListings = [];
  bool _loadingListings = true;

  // Listings set aside with "Edit later", shown on the Saved tab.
  List<ListingDraft> _drafts = const [];
  bool _loadingDrafts = true;

  /// The saved draft currently open in the form, if any: "Edit later"
  /// updates it in place and publishing removes it from Saved.
  String? _openDraftId;

  static const String _location = 'Tanauan, Batangas Philippines -4232';

  @override
  void initState() {
    super.initState();
    _checkSellerStatus();
    _loadUserName();
    _loadMyListings();
    _loadDefaultLocation();
    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final drafts = await ListingDraftStore.load();
    if (!mounted) return;
    setState(() {
      _drafts = drafts;
      _loadingDrafts = false;
    });
  }

  /// True once the seller has typed, picked or attached anything, i.e. when
  /// leaving would lose work.
  bool get _formHasInput =>
      _pickedImages.isNotEmpty ||
      _selectedCategory != null ||
      _selectedCondition != null ||
      [
        _titleController,
        _priceController,
        _descController,
        _breedController,
        _ageController,
        _weightController,
        _stockController,
      ].any((c) => c.text.trim().isNotEmpty);

  void _clearForm() {
    _titleController.clear();
    _priceController.clear();
    _descController.clear();
    _breedController.clear();
    _ageController.clear();
    _weightController.clear();
    _stockController.clear();
    _weightUnit = 'kg';
    _selectedCategory = null;
    _selectedSubcategory = null;
    _selectedCondition = null;
    _sellingMethod = 'Walk-in';
    _pickedImages.clear();
    _openDraftId = null;
  }

  Future<_LeaveChoice> _askLeaveChoice() async {
    const green = Color(0xFF0B5E3B);
    final choice = await showDialog<_LeaveChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Leave this listing?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'You\'ve started filling in this listing. Save it to finish '
              'later, or discard it.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: green,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, _LeaveChoice.editLater),
              child: const Text(
                'Edit later',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: green,
                side: const BorderSide(color: green),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, _LeaveChoice.keepEditing),
              child: const Text(
                'Keep editing',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, _LeaveChoice.discard),
              child: const Text('Discard listing'),
            ),
          ],
        ),
      ),
    );
    return choice ?? _LeaveChoice.keepEditing;
  }

  /// Asks what to do with a started listing before it would be lost.
  /// Returns true when it's safe to go ahead (saved or discarded).
  Future<bool> _resolveUnsavedForm() async {
    if (!_formHasInput) return true;
    switch (await _askLeaveChoice()) {
      case _LeaveChoice.keepEditing:
        if (mounted && _selectedTab != 1) setState(() => _selectedTab = 1);
        return false;
      case _LeaveChoice.discard:
        return true;
      case _LeaveChoice.editLater:
        return _saveDraft();
    }
  }

  /// Stores the form as a draft on the Saved tab.
  Future<bool> _saveDraft() async {
    final draft = ListingDraft(
      id: _openDraftId ?? '${DateTime.now().microsecondsSinceEpoch}',
      savedAt: DateTime.now(),
      title: _titleController.text.trim(),
      price: _priceController.text.trim(),
      description: _descController.text.trim(),
      breed: _breedController.text.trim(),
      age: _ageController.text.trim(),
      weight: _weightController.text.trim(),
      weightUnit: _weightUnit,
      stock: _stockController.text.trim(),
      category: _selectedCategory,
      subcategory: _selectedSubcategory,
      condition: _selectedCondition,
      location: _listingLocation,
      photos: [for (final p in _pickedImages) DraftPhoto(p.bytes, p.name)],
    );
    try {
      await ListingDraftStore.save(draft);
    } catch (e) {
      debugPrint('Save listing draft failed: $e');
      if (mounted) {
        showTopMessage(
          context,
          'Could not save this listing for later. Please try again.',
        );
      }
      return false;
    }
    await _loadDrafts();
    if (mounted) {
      showTopMessage(
        context,
        'Saved for later. You\'ll find it under "Saved".',
        isError: false,
        backgroundColor: const Color(0xFF0B5E3B),
      );
    }
    return true;
  }

  /// The close button and system back both land here.
  Future<void> _handleClose() async {
    if (_uploading || await _resolveUnsavedForm()) {
      if (mounted) Navigator.pop(context);
    }
  }

  /// Loads a saved draft into the Create Listing form.
  Future<void> _openDraft(ListingDraft draft) async {
    if (_openDraftId == draft.id) {
      setState(() => _selectedTab = 1);
      return;
    }
    if (!await _resolveUnsavedForm() || !mounted) return;
    final types = _subcategories[draft.category] ?? const <String>[];
    setState(() {
      _clearForm();
      _openDraftId = draft.id;
      _titleController.text = draft.title;
      _priceController.text = draft.price;
      _descController.text = draft.description;
      _breedController.text = draft.breed;
      _ageController.text = draft.age;
      _weightController.text = draft.weight;
      _stockController.text = draft.stock;
      _weightUnit = const {'g', 'kg', 'lbs'}.contains(draft.weightUnit)
          ? draft.weightUnit
          : 'kg';
      // Only restore picks that still exist, so a renamed category can't
      // leave a dropdown pointing at a missing value.
      _selectedCategory = _categories.contains(draft.category)
          ? draft.category
          : null;
      _selectedSubcategory = types.contains(draft.subcategory)
          ? draft.subcategory
          : null;
      _selectedCondition = _conditions.contains(draft.condition)
          ? draft.condition
          : null;
      if (draft.location != null) _listingLocation = draft.location;
      _pickedImages.addAll(
        draft.photos.map((p) => _PickedImage(p.bytes, p.name)),
      );
      _selectedTab = 1;
    });
  }

  Future<void> _confirmDeleteDraft(ListingDraft draft) async {
    final title = draft.title.isEmpty ? 'this draft' : '"${draft.title}"';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete draft',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Delete $title from Saved? This cannot be undone.',
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ListingDraftStore.delete(draft.id);
    } catch (e) {
      debugPrint('Delete listing draft failed: $e');
      if (mounted) {
        showTopMessage(
          context,
          'Could not delete that draft. Please try again.',
        );
      }
      return;
    }
    // The form keeps its contents; it just stops being tied to the draft.
    if (_openDraftId == draft.id) _openDraftId = null;
    await _loadDrafts();
  }

  /// The listing's location defaults to the user's profile location; the
  /// form's Edit button can override it for this post only.
  Future<void> _loadDefaultLocation() async {
    final loc =
        await LocationService.fetchUserLocation() ??
        await LocationService.adoptLocationFromAddress();
    if (mounted && _listingLocation == null && loc != null) {
      setState(() => _listingLocation = loc.name);
    }
  }

  /// Lets the seller pick a different city/municipality for this listing.
  /// Does not change their profile location.
  Future<void> _pickListingLocation() async {
    final city = await showCityPicker(
      context,
      selectedLabel: _listingLocation,
      subtitle: 'Pick the location for this listing.',
    );
    if (city == null || !mounted) return;
    setState(() => _listingLocation = city.label);
  }

  /// Listing anything requires a completed "Become a Seller" registration.
  /// Non-sellers are sent to the profile page with that form opened.
  Future<void> _checkSellerStatus() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final row = await supabase
          .from('users')
          .select('is_seller')
          .eq('id', userId)
          .maybeSingle();
      final isSeller = (row?['is_seller'] as bool?) ?? false;
      if (isSeller || !mounted) return;
      showTopMessage(
        context,
        'Please fill out "Become a Seller" first to post listings.',
      );
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const ProfilePage(openBecomeSeller: true),
        ),
      );
    } catch (e) {
      debugPrint('Failed to check seller status: $e');
    }
  }

  Future<void> _loadUserName() async {
    final name = await fetchCurrentUserName();
    if (mounted) setState(() => _userName = name);

    // Also load the avatar so the header shows the user's real photo.
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final row = await supabase
          .from('users')
          .select('avatar_url')
          .eq('id', userId)
          .maybeSingle();
      final url = (row?['avatar_url'] as String?)?.trim() ?? '';
      if (mounted && url.isNotEmpty) setState(() => _avatarUrl = url);
    } catch (_) {
      // Ignore — fall back to the default person icon.
    }
  }

  /// Loads the signed-in user's listings from Supabase, newest first.
  Future<void> _loadMyListings() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _loadingListings = false);
      return;
    }
    try {
      final rows = await supabase
          .from('listings')
          .select()
          .eq('seller_id', userId)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _myListings
          ..clear()
          ..addAll(
            (rows as List).map((r) {
              final row = r as Map<String, dynamic>;
              final img = (row['image_url'] as String?)?.trim() ?? '';
              final imgs =
                  (row['image_urls'] as List?)
                      ?.map((e) => '$e')
                      .where((e) => e.trim().isNotEmpty)
                      .toList() ??
                  <String>[];
              return <String, dynamic>{
                'id': row['id'],
                'name': (row['title'] as String?) ?? 'Untitled',
                'price': _formatPrice(row['price']),
                'image': img.isNotEmpty ? img : 'images/chicken.png',
                'isAsset': img.isEmpty,
                'images': imgs,
                'description': (row['description'] as String?) ?? '',
                'condition': (row['condition'] as String?) ?? '',
                'location': (row['location'] as String?) ?? '',
                'breed': (row['breed'] as String?) ?? '',
                'age': (row['age'] as String?) ?? '',
                'weight': (row['weight'] as String?) ?? '',
                'createdAt': '${row['created_at'] ?? ''}',
                'sellerId': '${row['seller_id'] ?? ''}',
                'status': (row['status'] as String?) ?? 'active',
              };
            }),
          );
        _loadingListings = false;
      });
    } catch (e) {
      debugPrint('Failed to load listings: $e');
      if (mounted) setState(() => _loadingListings = false);
    }
  }

  /// Formats a numeric price as e.g. "₱350" (no trailing ".0").
  String _formatPrice(dynamic raw) {
    final value = raw is num ? raw : (num.tryParse('$raw') ?? 0);
    final text = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
    return '₱$text';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _descController.dispose();
    _breedController.dispose();
    _ageController.dispose();
    _weightController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  void _showPhotoSourceSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add Photo',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFA7F3D0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      color: Color(0xFF0B5E3B),
                    ),
                  ),
                  title: const Text(
                    'Take a Photo',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Use your camera'),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(
                      ImageSource.camera,
                    ); // ✅ fixed import resolves this
                  },
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFA7F3D0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.photo_library_outlined,
                      color: Color(0xFF0B5E3B),
                    ),
                  ),
                  title: const Text(
                    'Choose from Files',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Pick from your gallery or files'),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.gallery); // ✅ fixed
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        // ✅ XFile resolved
        source: source,
        imageQuality: 85,
        maxWidth: 1080,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _pickedImages.add(_PickedImage(bytes, picked.name));
        });
      }
    } catch (e) {
      debugPrint('Image pick failed: $e');
      if (mounted) {
        showTopMessage(
          context,
          friendlyError(
            e,
            action: 'pick_listing_image',
            fallback: 'Could not open that photo. Please try another one.',
          ),
        );
      }
    }
  }

  Future<void> _publishListing() async {
    if (_uploading) return;
    final title = _titleController.text.trim();
    final price = _priceController.text.trim();
    final description = _descController.text.trim();
    final breed = _breedController.text.trim();
    final age = _ageController.text.trim();
    final weightValue = _weightController.text.trim();
    final weight = weightValue.isEmpty ? '' : '$weightValue $_weightUnit';
    final stockText = _stockController.text.trim();

    if (_pickedImages.isEmpty) {
      showTopMessage(context, 'Please add at least one photo.');
      return;
    }
    if (title.isEmpty ||
        price.isEmpty ||
        _selectedCategory == null ||
        (_subcategories.containsKey(_selectedCategory) &&
            _selectedSubcategory == null) ||
        _selectedCondition == null ||
        (_requiresAnimalDetails &&
            (breed.isEmpty || age.isEmpty || weight.isEmpty)) ||
        stockText.isEmpty ||
        description.isEmpty) {
      showTopMessage(context, 'Please fill in all fields.');
      return;
    }
    final priceValue = num.tryParse(price);
    if (priceValue == null) {
      showTopMessage(context, 'Please enter a valid price.');
      return;
    }
    final stockValue = int.tryParse(stockText);
    if (stockValue == null || stockValue < 1) {
      showTopMessage(context, 'Please enter a valid stock quantity.');
      return;
    }
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      showTopMessage(context, 'You are not signed in. Please log in again.');
      return;
    }

    // Subscription enforcement: publishing requires an active, admin-approved
    // plan and must respect the plan's active-listing limit.
    final entitlements = await SubscriptionService.activeEntitlements();
    if (!mounted) return;
    if (!entitlements.isActive || !entitlements.canCreateListings) {
      showTopMessage(
        context,
        'You need an active, admin-approved subscription plan to publish listings. '
        'Subscribe to a plan and wait for admin approval to continue.',
      );
      return;
    }

    final maxListings = entitlements.maxActiveListings;
    if (maxListings != null) {
      try {
        final activeRows = await supabase
            .from('listings')
            .select('id')
            .eq('seller_id', userId)
            .eq('status', 'active');
        final activeCount = (activeRows as List).length;
        if (activeCount >= maxListings) {
          if (!mounted) return;
          showTopMessage(
            context,
            'Your ${entitlements.planLabel} plan allows up to $maxListings active listings. '
            'Disable or delete an active listing, or upgrade your plan to publish more.',
          );
          return;
        }
      } catch (e) {
        if (!mounted) return;
        showTopMessage(
          context,
          friendlyError(
            e,
            action: 'check_listing_limit',
            fallback:
                'Could not verify your listing limit right now. Please try again.',
          ),
        );
        return;
      }
    }

    final images = List<_PickedImage>.from(_pickedImages);
    final publishedDraftId = _openDraftId;
    setState(() => _uploading = true);

    try {
      final imageUrls = <String>[];
      for (final image in images) {
        // Host each image on Cloudinary, then record it in test_img.
        final url = await uploadToCloudinary(image.bytes, image.name);
        if (url == null) {
          throw Exception('Cloudinary upload returned no URL.');
        }
        imageUrls.add(url);
        await supabase.from('test_img').insert({
          'file': image.name,
          'cloud_url': url,
          'user_id': userId,
        });
      }

      // The form's location (defaults to the profile location); fall back to
      // the saved profile location, then the default constant.
      final savedLocation = await LocationService.fetchUserLocation();

      // Persist the listing itself.
      await supabase.from('listings').insert({
        'title': title,
        'price': priceValue,
        'category': _selectedCategory,
        'subcategory': _selectedSubcategory,
        'condition': _selectedCondition,
        'selling_method': _sellingMethod,
        'description': description,
        'breed': _requiresAnimalDetails ? breed : '',
        'age': _requiresAnimalDetails ? age : '',
        'weight': _requiresAnimalDetails ? weight : '',
        'stock': stockValue,
        'location': _listingLocation ?? savedLocation?.name ?? _location,
        'status': 'active',
        'seller_id': userId,
        'image_url': imageUrls.isNotEmpty ? imageUrls.first : null,
        'image_urls': imageUrls,
      });

      // Refresh My Listings from the database so it reflects what's stored.
      await _loadMyListings();
    } catch (e) {
      if (!mounted) return;
      debugPrint('Publish listing failed: $e');
      setState(() => _uploading = false);
      showTopMessage(
        context,
        friendlyError(
          e,
          action: 'publish_listing',
          fallback: 'Could not post your listing. Please try again.',
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _clearForm();
      _uploading = false;
      _selectedTab = 0;
    });
    if (publishedDraftId != null) {
      try {
        await ListingDraftStore.delete(publishedDraftId);
      } catch (e) {
        debugPrint('Remove published draft failed: $e');
      }
      await _loadDrafts();
      if (!mounted) return;
    }

    showTopMessage(
      context,
      'Listing published successfully!',
      isError: false,
      backgroundColor: const Color(0xFF0B5E3B),
    );
  }

  /// Asks the user to confirm before permanently deleting a listing.
  Future<void> _confirmDeleteListing(int index) async {
    final title = (_myListings[index]['name'] as String?) ?? 'this listing';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Listing',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Permanently delete "$title"? This action cannot be undone.',
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) await _deleteListing(index);
  }

  /// Deletes a listing both locally and in Supabase.
  Future<void> _deleteListing(int index) async {
    final id = _myListings[index]['id'];
    setState(() => _myListings.removeAt(index));
    if (id == null) return;
    try {
      // Best-effort Cloudinary cleanup first — the function verifies ownership
      // and reads the image URLs from the row, so it must run before delete.
      await deleteListingImages('$id');
      await supabase.from('listings').delete().eq('id', id);
    } catch (e) {
      debugPrint('Delete listing failed: $e');
      if (mounted) {
        showTopMessage(
          context,
          friendlyError(
            e,
            action: 'delete_listing',
            fallback: 'Could not delete that listing. Please try again.',
          ),
        );
      }
      await _loadMyListings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleClose();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(
                top: 50,
                bottom: 16,
                left: 16,
                right: 16,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFF0B5E3B),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: _handleClose,
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      GestureDetector(
                        onTap: (_selectedTab == 1 && !_uploading)
                            ? _publishListing
                            : null,
                        child: Text(
                          _uploading ? 'Publishing…' : 'Publish',
                          style: TextStyle(
                            color: (_selectedTab == 1 && !_uploading)
                                ? Colors.white
                                : Colors.white54,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                          image: _avatarUrl.isNotEmpty
                              ? DecorationImage(
                                  image: NetworkImage(_avatarUrl),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: _avatarUrl.isNotEmpty
                            ? null
                            : const Icon(
                                Icons.person,
                                color: Colors.white,
                                size: 26,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _userName.isEmpty ? 'AniMart User' : _userName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'Listing on Marketplace',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _buildTabButton('My Listings', 0),
                      const SizedBox(width: 10),
                      _buildTabButton('Create Listing', 1),
                      const SizedBox(width: 10),
                      _buildTabButton(
                        _drafts.isEmpty ? 'Saved' : 'Saved (${_drafts.length})',
                        2,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (_selectedTab) {
                0 => _buildMyListings(),
                2 => _buildSaved(),
                _ => _buildCreateListing(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(String label, int index) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white24,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? const Color(0xFF0B5E3B) : Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildMyListings() {
    if (_loadingListings) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF0B5E3B)),
      );
    }

    if (_myListings.isEmpty) {
      return RefreshIndicator(
        color: const Color(0xFF0B5E3B),
        onRefresh: _loadMyListings,
        child: ListView(
          children: const [
            SizedBox(height: 160),
            Icon(Icons.inventory_2_outlined, size: 64, color: Colors.black26),
            SizedBox(height: 12),
            Text(
              'No listings yet.\nTap "Create Listing" to add one.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'My Listings (${_myListings.length})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _myListings.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.85,
            ),
            itemBuilder: (context, index) {
              final item = _myListings[index];
              final isAsset = item['isAsset'] as bool;

              return GestureDetector(
                onTap: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ProductDetailPage(
                        name: item['name'] as String,
                        price: item['price'] as String,
                        image: item['image'] as String,
                        images:
                            (item['images'] as List?)?.cast<String>() ??
                            const [],
                        description: item['description'] as String? ?? '',
                        condition: item['condition'] as String? ?? '',
                        sellerName: _userName,
                        location: item['location'] as String? ?? '',
                        breed: item['breed'] as String? ?? '',
                        age: item['age'] as String? ?? '',
                        weight: item['weight'] as String? ?? '',
                        createdAt: item['createdAt'] as String? ?? '',
                        listingId: '${item['id'] ?? ''}',
                        sellerId: item['sellerId'] as String? ?? '',
                        status: item['status'] as String? ?? 'active',
                      ),
                    ),
                  );
                  if (result == 'deleted' || result == 'updated')
                    _loadMyListings();
                },
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF0B5E3B),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    color: Colors.white,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(10),
                            topRight: Radius.circular(10),
                          ),
                          child: isAsset
                              ? Image.asset(
                                  item['image']!,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      _imagePlaceholder(),
                                )
                              : Image.network(
                                  item['image']!,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      _imagePlaceholder(),
                                ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['name']!,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  item['price']!,
                                  style: const TextStyle(
                                    color: Color(0xFF0B5E3B),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => _confirmDeleteListing(index),
                                  child: const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                    color: Colors.black38,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSaved() {
    if (_loadingDrafts) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF0B5E3B)),
      );
    }

    if (_drafts.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 160),
          Icon(Icons.bookmark_border, size: 64, color: Colors.black26),
          SizedBox(height: 12),
          Text(
            'No saved listings.\nTap "Edit later" when leaving a listing\n'
            'to finish it here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black45, fontSize: 14),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Saved (${_drafts.length})',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tap a listing to keep editing it. Saved on this device only.',
          style: TextStyle(fontSize: 12, color: Colors.black45),
        ),
        const SizedBox(height: 12),
        for (final draft in _drafts) ...[
          _buildDraftCard(draft),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildDraftCard(ListingDraft draft) {
    const green = Color(0xFF0B5E3B);
    final details = [
      if (draft.subcategory != null)
        draft.subcategory!
      else if (draft.category != null)
        draft.category!,
      if (draft.price.isNotEmpty) '₱${draft.price}',
    ].join(' · ');
    final isOpen = _openDraftId == draft.id;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDraft(draft),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: green, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: draft.photos.isEmpty
                      ? _imagePlaceholder()
                      : Image.memory(
                          draft.photos.first.bytes,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _imagePlaceholder(),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      draft.title.isEmpty ? 'Untitled listing' : draft.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: draft.title.isEmpty
                            ? Colors.black45
                            : Colors.black87,
                      ),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: green,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      isOpen
                          ? 'Open in Create Listing'
                          : _savedLabel(draft.savedAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: isOpen ? green : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete draft',
                onPressed: () => _confirmDeleteDraft(draft),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: Colors.black38,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _savedLabel(DateTime savedAt) {
    final diff = DateTime.now().difference(savedAt);
    if (diff.inMinutes < 1) return 'Saved just now';
    if (diff.inHours < 1) return 'Saved ${diff.inMinutes} min ago';
    if (diff.inDays < 1) return 'Saved ${diff.inHours} h ago';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final date = '${months[savedAt.month - 1]} ${savedAt.day}';
    return savedAt.year == DateTime.now().year
        ? 'Saved $date'
        : 'Saved $date, ${savedAt.year}';
  }

  Widget _imagePlaceholder() {
    return Container(
      color: const Color(0xFFA7F3D0),
      child: const Icon(
        Icons.image_not_supported_outlined,
        color: Colors.white54,
        size: 40,
      ),
    );
  }

  Widget _buildCreateListing() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7E0),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF2C94C)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Color(0xFFB7791F), size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Notice: A 20% downpayment is required from the buyer to reserve a listing.',
                    style: TextStyle(fontSize: 12.5, color: Colors.black87),
                  ),
                ),
              ],
            ),
          ),
          if (_pickedImages.isEmpty)
            GestureDetector(
              onTap: _showPhotoSourceSheet,
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2A3A),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.image_outlined,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Add Photos',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 100,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pickedImages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == _pickedImages.length) {
                        return GestureDetector(
                          onTap: _showPhotoSourceSheet,
                          child: Container(
                            width: 90,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFF0B5E3B),
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              color: const Color(0xFFA7F3D0),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_outlined,
                                  color: Color(0xFF0B5E3B),
                                  size: 28,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Add more',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF0B5E3B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return Stack(
                        children: [
                          Container(
                            width: 90,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF0B5E3B),
                                width: 1.5,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.memory(
                                _pickedImages[index].bytes,
                                fit: BoxFit.cover,
                                width: 90,
                                height: 100,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 2,
                            right: 10,
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _pickedImages.removeAt(index)),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_pickedImages.length} photo(s) selected',
                  style: const TextStyle(fontSize: 12, color: Colors.black45),
                ),
              ],
            ),

          const SizedBox(height: 24),
          _buildInputField(controller: _titleController, hint: 'Title'),
          const SizedBox(height: 12),
          _buildInputField(
            controller: _priceController,
            hint: 'Price',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            prefixText: '₱ ',
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
          ),
          const SizedBox(height: 12),
          _buildDropdown(
            hint: 'Category',
            value: _selectedCategory,
            items: _categories,
            onChanged: (val) => setState(() {
              _selectedCategory = val;
              // The type list depends on the category, so reset it.
              _selectedSubcategory = null;
              if (!_animalCategories.contains(val)) {
                _breedController.clear();
                _ageController.clear();
                _weightController.clear();
              }
            }),
          ),
          // Type within the chosen category (e.g. Poultry → Chicken).
          if (_selectedCategory != null &&
              _subcategories.containsKey(_selectedCategory)) ...[
            const SizedBox(height: 12),
            _buildDropdown(
              hint: 'Type of ${_selectedCategory!}',
              value: _selectedSubcategory,
              items: _subcategories[_selectedCategory]!,
              onChanged: (val) => setState(() => _selectedSubcategory = val),
            ),
          ],
          const SizedBox(height: 12),
          _buildDropdown(
            hint: 'Condition',
            value: _selectedCondition,
            items: _conditions,
            onChanged: (val) => setState(() => _selectedCondition = val),
          ),
          const SizedBox(height: 12),
          _buildDropdown(
            hint: 'Selling method',
            value: _sellingMethod,
            items: const [
              'Walk-in',
              'Meet-up',
              'Delivery',
              'Walk-in or Meet-up',
            ],
            onChanged: (val) => setState(() => _sellingMethod = val!),
          ),
          const SizedBox(height: 12),
          if (_requiresAnimalDetails) ...[
            _buildInputField(controller: _breedController, hint: 'Breed'),
            const SizedBox(height: 12),
            _buildInputField(
              controller: _ageController,
              hint: 'Age (e.g. 3 months)',
            ),
            const SizedBox(height: 12),
            _buildInputField(
              controller: _weightController,
              hint: 'Weight (e.g. 1.5)',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              suffix: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _weightUnit,
                  isDense: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: Colors.black38,
                    size: 18,
                  ),
                  style: const TextStyle(color: Colors.black87, fontSize: 14),
                  items: const [
                    DropdownMenuItem(value: 'g', child: Text('g')),
                    DropdownMenuItem(value: 'kg', child: Text('kg')),
                    DropdownMenuItem(value: 'lbs', child: Text('lbs')),
                  ],
                  onChanged: (val) => setState(() => _weightUnit = val ?? 'kg'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildInputField(
            controller: _stockController,
            hint: 'Stock (quantity available)',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(10),
            ),
            child: TextField(
              controller: _descController,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Description',
                hintStyle: TextStyle(color: Colors.black38, fontSize: 14),
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(14),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Location',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0B5E3B),
                  ),
                ),
                GestureDetector(
                  onTap: _pickListingLocation,
                  child: const Text(
                    'Edit',
                    style: TextStyle(fontSize: 13, color: Color(0xFF0B5E3B)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              // Defaults to the profile location until edited for this post.
              _listingLocation ?? _location,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _uploading ? null : _publishListing,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0B5E3B),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: _uploading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Publish Listing',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    String? prefixText,
    Widget? suffix,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        decoration: InputDecoration(
          hintText: hint,
          prefixText: prefixText,
          suffix: suffix,
          hintStyle: const TextStyle(color: Colors.black38, fontSize: 14),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildDropdown({
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          hint: Text(
            hint,
            style: const TextStyle(color: Colors.black38, fontSize: 14),
          ),
          value: value,
          icon: const Icon(Icons.keyboard_arrow_down, color: Colors.black38),
          items: items
              .map((item) => DropdownMenuItem(value: item, child: Text(item)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

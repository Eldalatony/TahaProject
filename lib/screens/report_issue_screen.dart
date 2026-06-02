import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({super.key});

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  String? _selectedCategory;
  XFile? _image;
  bool _isSubmitting = false;
  bool _isLocating = false;

  static const List<String> _categories = [
    'Pothole',
    'Street Lighting',
    'Damaged Signage',
    'Road Obstruction',
    'Drainage Issue',
    'Other',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 70,
    );
    if (file != null) setState(() => _image = file);
  }

  Future<void> _detectLocation() async {
    setState(() => _isLocating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showError('Location services are disabled. Please enable them in settings.');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError('Location permission denied.');
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        _showError('Location permission permanently denied. Enable it in app settings.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );

      _locationController.text =
          '${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';
    } catch (e) {
      _showError('Could not get location. Please enter it manually.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
    );
  }

  Future<void> _submitClaim() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      _showError('Please select a category.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await FirebaseFirestore.instance.collection('claims').add({
        'citizenId': uid,
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'issueType': _selectedCategory,
        'status': 'reported',
        'location': _locationController.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Claim submitted successfully!'),
          backgroundColor: AppColors.accent,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      _showError('Failed to submit claim: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg1,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false),
            child: Image.asset('assets/logo.png', width: 36, height: 36),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),

              _sectionLabel('Claim Title'),
              AppTextFormField(
                controller: _titleController,
                hint: 'Enter issue title',
                icon: Icons.title,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Please enter a title' : null,
              ),
              const SizedBox(height: 20),

              _sectionLabel('Issue Type'),
              _buildCategoryDropdown(),
              const SizedBox(height: 20),

              _sectionLabel('Description'),
              AppTextFormField(
                controller: _descriptionController,
                hint: 'Describe the road issue briefly',
                icon: Icons.description_outlined,
                maxLines: 4,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Please enter a description' : null,
              ),
              const SizedBox(height: 20),

              _sectionLabel('Photo (optional)'),
              _buildPhotoPicker(),
              const SizedBox(height: 20),

              _sectionLabel('Location'),
              _buildLocationSection(),
              const SizedBox(height: 36),

              PrimaryButton(
                label: 'Submit Claim',
                onPressed: _submitClaim,
                isLoading: _isSubmitting,
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
              color: AppColors.accentLighter,
              fontSize: 14,
              fontWeight: FontWeight.w600),
        ),
      );

  Widget _buildCategoryDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withOpacity(0.15)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButtonFormField<String>(
          value: _selectedCategory,
          dropdownColor: AppColors.bg2,
          icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.accentLighter),
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: const InputDecoration(
            border: InputBorder.none,
            prefixIcon: Icon(Icons.layers_outlined, color: AppColors.accentLighter, size: 20),
            prefixIconConstraints: BoxConstraints(minWidth: 40),
          ),
          hint: const Text('Select Category', style: TextStyle(color: Colors.white54)),
          items: _categories
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
          onChanged: (val) => setState(() => _selectedCategory = val),
        ),
      ),
    );
  }

  Widget _buildPhotoPicker() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: _image != null
                ? AppColors.accent.withOpacity(0.6)
                : Colors.white.withOpacity(0.15),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _image != null ? Icons.check_circle_outline : Icons.camera_alt_outlined,
              color: _image != null ? Colors.green : AppColors.accentLighter,
              size: 20,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _image == null ? 'Take / Choose Photo' : _image!.name,
                style: TextStyle(
                    color: _image != null ? Colors.green : Colors.white, fontSize: 15),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.location_on, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _locationController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: 'Enter location or detect automatically',
                    hintStyle: TextStyle(color: Colors.white38),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Please enter a location'
                      : null,
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 20),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _isLocating ? null : _detectLocation,
              icon: _isLocating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          color: AppColors.accentLight, strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location, size: 18, color: AppColors.accentLight),
              label: Text(
                _isLocating ? 'Detecting location...' : 'Use My Current Location',
                style: const TextStyle(color: AppColors.accentLight, fontSize: 13),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.centerLeft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

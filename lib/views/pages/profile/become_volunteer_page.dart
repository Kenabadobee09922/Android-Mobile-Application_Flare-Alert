import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:path/path.dart' as p;

class BecomeVolunteerPage extends StatefulWidget {
  const BecomeVolunteerPage({super.key});

  @override
  State<BecomeVolunteerPage> createState() => _BecomeVolunteerPageState();
}

class _BecomeVolunteerPageState extends State<BecomeVolunteerPage> {
  final _formKey = GlobalKey<FormState>();

  // --- NEW: Brigade State ---
  String? _selectedBrigadeId;
  String? _selectedBrigadeName;

  // --- Controllers ---
  // Personal Info
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _middleNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _emergencyContactPhoneController = TextEditingController();
  DateTime? _dateOfBirth;

  // Address
  final TextEditingController _stateProvinceController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _barangayController = TextEditingController();
  final TextEditingController _zipCodeController = TextEditingController();
  final TextEditingController _houseStreetController = TextEditingController();
  String? _selectedCountry = 'Philippines'; // Default to Philippines
  bool _isPermanentAddress = true;

  // Experience & Skills
  final TextEditingController _medicalConditionsController = TextEditingController();
  final TextEditingController _specialSkillsController = TextEditingController();

  // ID Details
  final TextEditingController _idNumberController = TextEditingController();
  final TextEditingController _idExpirationDateController = TextEditingController();

  // Image variables
  final ImagePicker _picker = ImagePicker();
  XFile? _idFrontPhoto;
  XFile? _idBackPhoto;

  // State for selections
  String? _selectedExperience;
  String? _selectedResponseRadius;

  // State for checkboxes
  bool _isCprCertified = false;
  bool _isFirstAidCertified = false;
  bool _isEmtLicensed = false;
  bool _isFirefighterCertified = false;

  bool _availableWeekdays = false;
  bool _availableWeekends = false;
  bool _availableDaytime = false;
  bool _availableNighttime = false;

  bool _consentBackgroundCheck = false;
  bool _acknowledgeLiability = false;
  bool _commitToTraining = false;

  bool _isSubmitting = false;

  // Cloudinary instance
  final cloudinary = CloudinaryPublic(
    'df3rca64q', // Your Cloud Name
    'ImageVideo_reports', // Your Upload Preset
    cache: false,
  );

  @override
  void dispose() {
    // Dispose all controllers
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _emergencyContactPhoneController.dispose();
    _medicalConditionsController.dispose();
    _specialSkillsController.dispose();
    _idNumberController.dispose();
    _idExpirationDateController.dispose();
    _stateProvinceController.dispose();
    _cityController.dispose();
    _barangayController.dispose();
    _zipCodeController.dispose();
    _houseStreetController.dispose();
    super.dispose();
  }

  // --- Image Picker Function ---
  Future<XFile?> _pickImage(ImageSource source) async {
    try {
      final XFile? photo = await _picker.pickImage(source: source);
      return photo;
    } catch (e) {
      print("Failed to pick image: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick image: ${e.toString()}')),
        );
      }
      return null;
    }
  }

  // --- Image Upload Function ---
  Future<String?> _handleUpload(XFile file) async {
    try {
      CloudinaryResponse response = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(file.path, resourceType: CloudinaryResourceType.Image),
      );
      return response.secureUrl;
    } catch (e) {
      print("Error uploading to Cloudinary: $e");
      return null;
    }
  }

  // --- Date Picker Function ---
  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime.now().subtract(const Duration(days: 365 * 18)),
      firstDate: DateTime(1920),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 16)),
    );
    if (picked != null && picked != _dateOfBirth) {
      setState(() {
        _dateOfBirth = picked;
      });
    }
  }

  // --- UPGRADED: Dynamic Count Bottom Sheet Modal ---
  void _showBrigadeSelectionModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.only(top: 10, left: 16, right: 16, bottom: 20),
          height: MediaQuery.of(context).size.height * 0.5, 
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle UI
              Center(
                child: Container(
                  width: 40, height: 5,
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                "Select Your Brigade", 
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
              ),
              const SizedBox(height: 10),
              
              // The Live List from Firestore
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('brigades').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) return const Center(child: Text("Error loading data"));
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Colors.red));

                    if (snapshot.data!.docs.isEmpty) {
                      return const Center(child: Text("No Brigades registered yet."));
                    }

                    return ListView.builder(
                      itemCount: snapshot.data!.docs.length,
                      itemBuilder: (context, index) {
                        var doc = snapshot.data!.docs[index];
                        
                        var data = doc.data() as Map<String, dynamic>? ?? {};
                        String bName = data.containsKey('brigadeName') ? data['brigadeName'] : 'Unnamed Brigade';

                        // --- THE MAGIC: Dynamic Counting ---
                        return FutureBuilder<AggregateQuerySnapshot>(
                          future: FirebaseFirestore.instance
                              .collection('users')
                              .where('brigadeId', isEqualTo: doc.id)
                              .count()
                              .get(),
                          builder: (context, countSnapshot) {
                            
                            // While waiting for the server to count, show a loading text
                            String subtitleText = "Calculating members...";
                            
                            if (countSnapshot.connectionState == ConnectionState.done) {
                              int actualCount = countSnapshot.data?.count ?? 0;
                              subtitleText = "$actualCount Registered Members";
                            }

                            return Card(
                              elevation: 1,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              child: ListTile(
                                leading: const Icon(Icons.shield, color: Colors.red),
                                title: Text(bName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(subtitleText),
                                trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                                onTap: () {
                                  // Save the selection and close the menu
                                  setState(() {
                                    _selectedBrigadeId = doc.id;
                                    _selectedBrigadeName = bName;
                                  });
                                  Navigator.pop(context); 
                                },
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
  
  // --- Submit Application Function ---
  Future<void> _submitVolunteerApplication() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return; // Form is invalid
    }
    
    // --- ADDED: Brigade Selection Check ---
    if (_selectedBrigadeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Brigade Team.')),
      );
      return;
    }

    if (!_consentBackgroundCheck || !_acknowledgeLiability || !_commitToTraining) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please agree to all Legal & Safety terms.')),
      );
      return;
    }
    if (_idFrontPhoto == null || _idBackPhoto == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload both Front and Back ID photos.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User not logged in.')),
        );
      }
      setState(() {
        _isSubmitting = false;
      });
      return;
    }

    try {
      // Upload Images
      String? idFrontUrl = await _handleUpload(_idFrontPhoto!);
      String? idBackUrl = await _handleUpload(_idBackPhoto!);

      if (idFrontUrl == null || idBackUrl == null) {
        throw Exception("Failed to upload ID photos. Please try again.");
      }

      // Prepare data map for Firestore
      Map<String, dynamic> volunteerData = {
        'uid': user.uid,
        'email': user.email,
        'brigadeId': _selectedBrigadeId, // Link to team
        'brigadeName': _selectedBrigadeName, // Save team name
        'applicationStatus': 'pending',
        'appliedAt': FieldValue.serverTimestamp(),
        'personalInfo': {
          'firstName': _firstNameController.text.trim(),
          'middleName': _middleNameController.text.trim(),
          'lastName': _lastNameController.text.trim(),
          'dateOfBirth': _dateOfBirth != null ? Timestamp.fromDate(_dateOfBirth!) : null,
          'emergencyContactPhone': _emergencyContactPhoneController.text.trim(),
        },
        'currentAddress': {
          'country': _selectedCountry,
          'stateProvince': _stateProvinceController.text.trim(),
          'city': _cityController.text.trim(),
          'barangay': _barangayController.text.trim(),
          'zipCode': _zipCodeController.text.trim(),
          'houseStreet': _houseStreetController.text.trim(),
          'isPermanentAddress': _isPermanentAddress,
        },
        'medicalConditions': _medicalConditionsController.text.trim(),
        'skillsAndExperience': {
          'experienceLevel': _selectedExperience,
          'specialSkills': _specialSkillsController.text.trim(),
          'certifications': {
            'cprCertified': _isCprCertified,
            'firstAidCertified': _isFirstAidCertified,
            'emtLicensed': _isEmtLicensed,
            'firefighterCertified': _isFirefighterCertified,
          },
        },
        'idDetails': {
          'idNumber': _idNumberController.text.trim(),
          'expirationDate': _idExpirationDateController.text.trim(),
          'idFrontUrl': idFrontUrl,
          'idBackUrl': idBackUrl,
        },
        'availability': {
          'responseRadius': _selectedResponseRadius,
          'weekdays': _availableWeekdays,
          'weekends': _availableWeekends,
          'daytime': _availableDaytime,
          'nighttime': _availableNighttime,
        },
        'legalSafety': {
          'consentBackgroundCheck': _consentBackgroundCheck,
          'acknowledgeLiability': _acknowledgeLiability,
          'commitToTraining': _commitToTraining,
        },
      };

      // Save to volunteerApplications collection
      await FirebaseFirestore.instance
          .collection('volunteerApplications')
          .doc(user.uid)
          .set(volunteerData);

      // Update User Profile
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'verificationStatus': 'pending',
        'brigadeId': _selectedBrigadeId, // Quick reference on the user profile
      }, SetOptions(merge: true)); 

      // --- ADDED: Increment Brigade Member Count ---
      // --- ADDED: Increment Count AND Add User to Brigade List ---
      await FirebaseFirestore.instance
          .collection('brigades')
          .doc(_selectedBrigadeId)
          .update({
        'memberCount': FieldValue.increment(1),
        'members': FieldValue.arrayUnion([user.uid]) // <-- THIS ADDS THEM TO THE COLLECTION
      });
      // -----------------------------------------------------------
      // ---------------------------------------------

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Application submitted successfully!')),
        );
        Navigator.of(context).pop(); // Go back to the profile page
      }
    } catch (e) {
      print("Error submitting application: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // --- Helper Widgets ---
  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.only(bottom: 15.0),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.red.shade600),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 25),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionGridItem(String label, String value, IconData icon) {
    bool isSelected = _selectedExperience == value;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedExperience = value;
        });
      },
      child: Card(
        color: isSelected ? Colors.red.shade100 : Colors.white,
        elevation: isSelected ? 3 : 1,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
                color: isSelected ? Colors.red.shade600 : Colors.grey.shade300,
                width: 1.5)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 30,
                color: isSelected ? Colors.red.shade600 : Colors.grey.shade600),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: isSelected ? Colors.red.shade800 : Colors.grey.shade800,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadButton({
    required String label,
    required XFile? file,
    required VoidCallback onPressed,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: Icon(file == null ? Icons.upload_file : Icons.check_circle,
              color: file == null ? Colors.grey.shade700 : Colors.green),
          label: Text(
            file == null ? 'Select Image' : p.basename(file.path),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: file == null ? Colors.grey.shade700 : Colors.green),
          ),
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 40),
            side: BorderSide(
                color: file == null ? Colors.grey.shade400 : Colors.green),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.0),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(15.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 40), // Top padding
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop(); // Go back to profile page
                  },
                  icon: const Icon(Icons.arrow_back_ios,
                      size: 18, color: Colors.blue),
                  label: const Text('Back to Profile',
                      style: TextStyle(color: Colors.blue)),
                ),
              ),
              const SizedBox(height: 15),
              const Center(
                child: Column(
                  children: [
                    Text(
                      'Become a Volunteer',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Join our emergency response team',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),

              // --- Personal Information ---
              _buildSectionCard(
                title: 'Personal Information',
                icon: Icons.person_outline,
                children: [
                  TextFormField(
                    controller: _firstNameController,
                    decoration: const InputDecoration(
                      labelText: 'First Name',
                      hintText: 'Enter your first name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your first name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _middleNameController,
                    decoration: const InputDecoration(
                      labelText: 'Middle Name (Optional)',
                      hintText: 'Enter your middle name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _lastNameController,
                    decoration: const InputDecoration(
                      labelText: 'Last Name',
                      hintText: 'Enter your last name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your last name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Date of Birth',
                      hintText: _dateOfBirth == null
                          ? 'Select your date of birth'
                          : '${_dateOfBirth!.month}/${_dateOfBirth!.day}/${_dateOfBirth!.year}',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.calendar_today),
                        onPressed: () => _selectDate(context),
                      ),
                    ),
                    onTap: () => _selectDate(context),
                    validator: (value) {
                      if (_dateOfBirth == null) {
                        return 'Please select your date of birth';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),

                  // --- Address Fields ---
                  const Text('Current Address',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      labelText: 'Country',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                    ),
                    value: _selectedCountry,
                    items: ['Philippines', 'USA', 'Canada', 'Other']
                        .map((label) => DropdownMenuItem(
                              value: label,
                              child: Text(label),
                            ))
                        .toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedCountry = value;
                      });
                    },
                    validator: (value) =>
                        value == null ? 'Please select a country' : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _stateProvinceController,
                    decoration: const InputDecoration(
                      labelText: 'State / Province',
                      hintText: 'Enter state/province',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please enter a state/province'
                        : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _cityController,
                    decoration: const InputDecoration(
                      labelText: 'City',
                      hintText: 'Enter city',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please enter a city'
                        : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _barangayController,
                    decoration: const InputDecoration(
                      labelText: 'Barangay',
                      hintText: 'Enter barangay',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please enter a barangay'
                        : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _zipCodeController,
                    decoration: const InputDecoration(
                      labelText: 'Zip Code',
                      hintText: 'Enter zip code',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please enter a zip code'
                        : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _houseStreetController,
                    decoration: const InputDecoration(
                      labelText: 'House / Unit Number, Building Name, Street Name',
                      hintText: 'Enter house/unit no., building name, street',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    maxLines: 2,
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please enter your street address'
                        : null,
                  ),
                  CheckboxListTile(
                    title: const Text('Use this as my permanent address'),
                    value: _isPermanentAddress,
                    onChanged: (bool? value) {
                      setState(() {
                        _isPermanentAddress = value ?? true;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),

                  const Divider(height: 25),

                  TextFormField(
                    controller: _emergencyContactPhoneController,
                    decoration: const InputDecoration(
                      labelText: 'Emergency Contact Phone',
                      hintText: '(XXX) XXX-XXXX',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.phone,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter an emergency contact phone';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _medicalConditionsController,
                    decoration: const InputDecoration(
                      labelText: 'Medical Conditions',
                      hintText: 'Any medical conditions (optional)',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    maxLines: 3,
                  ),
                ],
              ),

              // --- ADDED: Organization & Team Section (Clickable UI) ---
              _buildSectionCard(
                title: 'Organization & Team',
                icon: Icons.group_work_outlined,
                children: [
                  const Text(
                    'Select your Volunteer Brigade Team',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87),
                  ),
                  const SizedBox(height: 12),
                  
                  // --- THE CLICKABLE BUTTON ---
                  InkWell(
                    onTap: _showBrigadeSelectionModal, // Opens the bottom sheet
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _selectedBrigadeId == null ? Colors.grey.shade400 : Colors.red.shade400, 
                          width: 1.5
                        ),
                        borderRadius: BorderRadius.circular(10),
                        color: _selectedBrigadeId == null ? Colors.transparent : Colors.red.shade50,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(
                                  _selectedBrigadeId == null ? Icons.search : Icons.check_circle, 
                                  color: _selectedBrigadeId == null ? Colors.grey : Colors.red
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _selectedBrigadeName ?? "Tap here to select a Brigade...",
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: _selectedBrigadeId == null ? FontWeight.normal : FontWeight.bold,
                                      color: _selectedBrigadeId == null ? Colors.grey.shade700 : Colors.black87,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                  // --- END OF NEW BUTTON ---

                  const SizedBox(height: 10),
                  const Text(
                    "Note: You must belong to a brigade with at least 6 members to deploy to a scene.",
                    style: TextStyle(fontSize: 11, color: Colors.grey, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // --- Experience & Skills ---
              _buildSectionCard(
                title: 'Experience & Skills',
                icon: Icons.star_outline,
                children: [
                  const Text('Previous Emergency Response Experience',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    childAspectRatio: 2.5 / 1.5,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    children: [
                      _buildSelectionGridItem('No Experience', 'no_experience', Icons.do_not_disturb_on_outlined),
                      _buildSelectionGridItem('Basic Training', 'basic_training', Icons.school_outlined),
                      _buildSelectionGridItem('Certified', 'certified', Icons.verified_outlined),
                      _buildSelectionGridItem('Professional', 'professional', Icons.military_tech_outlined),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text('Certifications (Select all that apply)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  CheckboxListTile(
                    title: const Text('CPR Certified'),
                    value: _isCprCertified,
                    onChanged: (bool? value) {
                      setState(() {
                        _isCprCertified = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('First Aid Certified'),
                    value: _isFirstAidCertified,
                    onChanged: (bool? value) {
                      setState(() {
                        _isFirstAidCertified = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('EMT License'),
                    value: _isEmtLicensed,
                    onChanged: (bool? value) {
                      setState(() {
                        _isEmtLicensed = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('Firefighter Certified'),
                    value: _isFirefighterCertified,
                    onChanged: (bool? value) {
                      setState(() {
                        _isFirefighterCertified = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _specialSkillsController,
                    decoration: const InputDecoration(
                      labelText: 'Special Skills',
                      hintText: 'Any other relevant skills (e.g., medical, heavy equipment)',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    maxLines: 3,
                  ),
                  const Divider(height: 30),
                  const Text('BFP / Fire Organization ID',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _idNumberController,
                    decoration: const InputDecoration(
                      labelText: 'ID Number',
                      hintText: 'Enter your organization ID number',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your ID number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: _idExpirationDateController,
                    decoration: const InputDecoration(
                      labelText: 'Expiration Date',
                      hintText: 'MM/YYYY',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.datetime,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter the expiration date';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  _buildUploadButton(
                    label: 'Upload ID (Front)',
                    file: _idFrontPhoto,
                    onPressed: () async {
                      XFile? pickedFile = await _pickImage(ImageSource.gallery);
                      if (pickedFile != null) {
                        setState(() {
                          _idFrontPhoto = pickedFile;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 15),
                  _buildUploadButton(
                    label: 'Upload ID (Back)',
                    file: _idBackPhoto,
                    onPressed: () async {
                      XFile? pickedFile = await _pickImage(ImageSource.gallery);
                      if (pickedFile != null) {
                        setState(() {
                          _idBackPhoto = pickedFile;
                        });
                      }
                    },
                  ),
                ],
              ),

              // --- Availability (Unchanged) ---
              _buildSectionCard(
                title: 'Availability',
                icon: Icons.access_time,
                children: [
                  const Text('Response Radius',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    value: _selectedResponseRadius,
                    hint: const Text('Select response radius'),
                    items: <String>['5 km', '10 km', '15 km', '20 km', 'Any']
                        .map<DropdownMenuItem<String>>((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      setState(() {
                        _selectedResponseRadius = newValue;
                      });
                    },
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please select a response radius';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  const Text('Availability Schedule',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          title: const Text('Weekdays'),
                          value: _availableWeekdays,
                          onChanged: (bool? value) {
                            setState(() {
                              _availableWeekdays = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          title: const Text('Weekends'),
                          value: _availableWeekends,
                          onChanged: (bool? value) {
                            setState(() {
                              _availableWeekends = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          title: const Text('Daytime (6AM-6PM)'),
                          value: _availableDaytime,
                          onChanged: (bool? value) {
                            setState(() {
                              _availableDaytime = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          title: const Text('Nighttime (6PM-6AM)'),
                          value: _availableNighttime,
                          onChanged: (bool? value) {
                            setState(() {
                              _availableNighttime = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // --- Legal & Safety (Unchanged) ---
              _buildSectionCard(
                title: 'Legal & Safety',
                icon: Icons.gavel_outlined,
                children: [
                  CheckboxListTile(
                    title: const Text(
                        'I consent to a background check for volunteer verification'),
                    value: _consentBackgroundCheck,
                    onChanged: (bool? value) {
                      setState(() {
                        _consentBackgroundCheck = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  CheckboxListTile(
                    title: const Text(
                        'I understand the risks involved and agree to the liability waiver'),
                    value: _acknowledgeLiability,
                    onChanged: (bool? value) {
                      setState(() {
                        _acknowledgeLiability = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  CheckboxListTile(
                    title: const Text(
                        'I commit to completing required safety training within 30 days'),
                    value: _commitToTraining,
                    onChanged: (bool? value) {
                      setState(() {
                        _commitToTraining = value ?? false;
                      });
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // --- Submit Button (Unchanged) ---
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitVolunteerApplication,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.send, size: 20),
                  label: Text(
                    _isSubmitting ? 'Submitting...' : 'Submit Volunteer Application',
                    style: const TextStyle(fontSize: 16),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade600,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 2,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
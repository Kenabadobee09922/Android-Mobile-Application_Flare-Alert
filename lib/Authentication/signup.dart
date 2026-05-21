import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flare_new/Authentication/signin.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:path/path.dart' as p;

// --- NEW IMPORTS FOR LOCATION ---
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class Signup extends StatefulWidget {
  const Signup({super.key});

  @override
  State<Signup> createState() => _SignupState();
}

class _SignupState extends State<Signup> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();
  final cloudinary = CloudinaryPublic(
    'df3rca64q', // Your Cloud Name
    'ImageVideo_reports', // Your Upload Preset
    cache: false,
  );

  XFile? _idFrontFile;
  XFile? _idBackFile;
  bool _isLoading = false;
  bool _isFetchingLocation = false; // Loading state for GPS

  final TextEditingController firstNameController = TextEditingController();
  final TextEditingController middleNameController = TextEditingController();
  final TextEditingController lastNameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  
  // --- NEW: Address Controller ---
  final TextEditingController addressController = TextEditingController();
  
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    firstNameController.dispose();
    middleNameController.dispose();
    lastNameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    addressController.dispose(); // Dispose the new controller
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  // --- NEW: Function to get Current Location and format Address ---
  Future<void> _getCurrentLocation() async {
    setState(() {
      _isFetchingLocation = true;
    });

    try {
      // 1. Check Permissions
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled. Please turn on GPS.');
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permissions are denied.');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions are permanently denied in your device settings.');
      }

      // 2. Get Coordinates
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);

      // 3. Translate Coordinates to Address (Geocoding)
      List<Placemark> placemarks = await placemarkFromCoordinates(
          position.latitude, position.longitude);

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        
        // Extract the specific parts you want: Street, Barangay (subLocality), City (locality)
        String street = place.street ?? '';
        String barangay = place.subLocality ?? '';
        String city = place.locality ?? '';

        // Combine them neatly, filtering out empty strings
        String fullAddress = [street, barangay, city]
            .where((part) => part.isNotEmpty)
            .join(', ');

        // Update the text field
        setState(() {
          addressController.text = fullAddress;
        });
      }
    } catch (e) {
      _showErrorSnackbar(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isFetchingLocation = false;
        });
      }
    }
  }

  Future<XFile?> _pickImage() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.gallery);
      return photo;
    } catch (e) {
      _showErrorSnackbar("Failed to pick image: ${e.toString()}");
      return null;
    }
  }

  Future<String?> _handleUpload(XFile file) async {
    try {
      CloudinaryResponse response = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(file.path,
            resourceType: CloudinaryResourceType.Image),
      );
      return response.secureUrl;
    } catch (e) {
      print("Error uploading to Cloudinary: $e");
      return null;
    }
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _signUp() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return; 
    }

    if (_idFrontFile == null || _idBackFile == null) {
      _showErrorSnackbar("Please upload both front and back ID photos.");
      return;
    }

    if (passwordController.text != confirmPasswordController.text) {
      _showErrorSnackbar("Passwords do not match.");
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      String? idFrontUrl = await _handleUpload(_idFrontFile!);
      String? idBackUrl = await _handleUpload(_idBackFile!);

      if (idFrontUrl == null || idBackUrl == null) {
        throw Exception("Failed to upload ID photos. Please try again.");
      }

      UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      User? user = userCredential.user;

      if (user != null && !user.emailVerified) {
        await user.sendEmailVerification();
      }

      String uid = user!.uid;
      
      String fullName = "${firstNameController.text.trim()} ${middleNameController.text.trim()} ${lastNameController.text.trim()}".replaceAll(RegExp(r'\s+'), ' ').trim();

      // --- SAVE ADDRESS TO FIRESTORE ---
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'firstName': firstNameController.text.trim(),
        'middleName': middleNameController.text.trim(),
        'lastName': lastNameController.text.trim(),
        'username': fullName, 
        'email': emailController.text.trim(),
        'phoneNumber': phoneController.text.trim(),
        'address': addressController.text.trim(), // <--- NEW DATA
        'role': 'citizen', 
        'verificationStatus': 'pending', 
        'validIdUrls': { 
          'front': idFrontUrl,
          'back': idBackUrl,
        },
        'createdAt': FieldValue.serverTimestamp(),
        'isOnline': false,
      });

      await FirebaseAuth.instance.signOut();

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const Signin()),
        );
        
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text("Verify Your Email"),
            content: Text("We have sent a verification link to ${emailController.text.trim()}. Please check your inbox (and spam folder) to verify your account before logging in."),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("OK"),
              )
            ],
          )
        );
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'weak-password') {
        _showErrorSnackbar('The password provided is too weak.');
      } else if (e.code == 'email-already-in-use') {
        _showErrorSnackbar('The account already exists for that email.');
      } else {
        _showErrorSnackbar(e.message ?? "An error occurred.");
      }
    } catch (e) {
      _showErrorSnackbar(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        padding: const EdgeInsets.only(top: 70),
        height: MediaQuery.of(context).size.height,
        width: MediaQuery.of(context).size.width,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage("assets/images/background.png"),
            fit: BoxFit.cover,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 30.0),
              child: Text(
                "Create your\nAccount!",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 40.0),
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(top: 30, left: 30, right: 30),
                width: MediaQuery.of(context).size.width,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(25),
                    topRight: Radius.circular(25),
                  ),
                ),
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        
                        const Text("First Name", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: firstNameController,
                          decoration: InputDecoration(
                            hintText: "Enter First Name",
                            prefixIcon: const Icon(Icons.person, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'First name is required';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),

                        const Text("Middle Name (Optional)", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: middleNameController,
                          decoration: InputDecoration(
                            hintText: "Enter Middle Name",
                            prefixIcon: const Icon(Icons.person_outline, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                        ),
                        const SizedBox(height: 16.0),

                        const Text("Last Name", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: lastNameController,
                          decoration: InputDecoration(
                            hintText: "Enter Last Name",
                            prefixIcon: const Icon(Icons.person, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Last name is required';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),
                        
                        const Divider(thickness: 1, color: Colors.grey),
                        const SizedBox(height: 16.0),

                        const Text("Email", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: emailController,
                          decoration: InputDecoration(
                            hintText: "Enter your email",
                            prefixIcon: const Icon(Icons.email, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          keyboardType: TextInputType.emailAddress,
                          validator: (value) {
                            if (value == null || !value.contains('@') || !value.contains('.')) {
                              return 'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),

                        const Text("Phone Number", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: phoneController,
                          decoration: InputDecoration(
                            hintText: "Enter your Phone Number",
                            prefixIcon: const Icon(Icons.phone, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          keyboardType: TextInputType.phone,
                           validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your phone number';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),

                        // --- NEW: ADDRESS FIELD WITH GPS BUTTON ---
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text("Address", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                            TextButton.icon(
                              onPressed: _isFetchingLocation ? null : _getCurrentLocation,
                              icon: _isFetchingLocation 
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.my_location, size: 18, color: Colors.blue),
                              label: Text(
                                _isFetchingLocation ? "Locating..." : "Use Current Location",
                                style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            )
                          ],
                        ),
                        TextFormField(
                          controller: addressController,
                          maxLines: 2, // Gives a little more room for a full address
                          decoration: InputDecoration(
                            hintText: "Enter your Street, Barangay, City",
                            prefixIcon: const Icon(Icons.home, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                           validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your address or use GPS';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),

                        const Text("Password", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: passwordController,
                          obscureText: true,
                          decoration: InputDecoration(
                            hintText: "Enter your password (Min 12 chars)",
                            prefixIcon: const Icon(Icons.lock, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          validator: (value) {
                            if (value == null || value.length < 12) {
                              return 'Password MUST be at least 12 characters';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16.0),

                        const Text("Confirm Password", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: confirmPasswordController,
                          obscureText: true,
                          decoration: InputDecoration(
                            hintText: "Confirm your password",
                            prefixIcon: const Icon(Icons.confirmation_number, color: Colors.black),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          style: const TextStyle(color: Colors.black87, fontSize: 16),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please confirm your password';
                            }
                            if (value != passwordController.text) {
                              return 'Passwords do not match';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 24.0),
                        
                        _buildUploadButton(
                          label: 'Valid ID (Front)',
                          file: _idFrontFile,
                          onPressed: () async {
                            XFile? pickedFile = await _pickImage();
                            if (pickedFile != null) {
                              setState(() {
                                _idFrontFile = pickedFile;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 16.0),
                        _buildUploadButton(
                          label: 'Valid ID (Back)',
                          file: _idBackFile,
                          onPressed: () async {
                            XFile? pickedFile = await _pickImage();
                            if (pickedFile != null) {
                              setState(() {
                                _idBackFile = pickedFile;
                              });
                            }
                          },
                        ),

                        const SizedBox(height: 30.0),
                        
                        GestureDetector(
                          onTap: _isLoading ? null : _signUp,
                          child: Container(
                            height: 60,
                            width: MediaQuery.of(context).size.width,
                            decoration: BoxDecoration(
                              image: const DecorationImage(
                                image: AssetImage(
                                    "assets/images/background.png"),
                                fit: BoxFit.cover,
                              ),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Center(
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 3,
                                      ),
                                    )
                                  : const Text(
                                      "Sign Up",
                                      style: TextStyle(
                                        color:
                                            Color.fromARGB(255, 230, 230, 230),
                                        fontSize: 24.0,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 20.0),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Text(
                                  "Already have an account?",
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => const Signin(),
                                      ),
                                    );
                                  },
                                  child: const Text(
                                    "SIGN IN",
                                    style: TextStyle(
                                      color: Colors.blue,
                                      fontSize: 18.0,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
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
        Text(
          label,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: Icon(file == null ? Icons.upload_file : Icons.check_circle,
              color: file == null ? Colors.grey.shade700 : Colors.green),
          label: Text(
            file == null ? 'Select ID Photo' : p.basename(file.path),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: file == null ? Colors.grey.shade700 : Colors.green),
          ),
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 50),
            side: BorderSide(
                color: file == null ? Colors.grey.shade400 : Colors.green),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10.0),
            ),
          ),
        ),
      ],
    );
  }
}

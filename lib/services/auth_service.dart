import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
//import 'package:flare_new/model/user.dart';

ValueNotifier<AuthService> authService = ValueNotifier(AuthService());

class AuthService {
  final FirebaseAuth firebaseAuth = FirebaseAuth.instance;

User? get currentUser => firebaseAuth.currentUser;

Stream<User?> get authStateChanges => firebaseAuth.authStateChanges();

Future<UserCredential>signIn({
  required String email,
  required String password,
}) async{
  return await firebaseAuth.signInWithEmailAndPassword(
    email: email, password: password);
}
 Future<UserCredential> createAccount({
  required String email,
  required String password,
  required String fullName,
  required String phoneNumber,
}) async {
  try {
    UserCredential userCredential = await firebaseAuth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    // Update the user's display name in Firebase Auth
    await userCredential.user?.updateDisplayName(fullName);

    // Save additional user data (phone number) to Firestore
    if (userCredential.user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'fullName': fullName,
        'email': email,
        'phoneNumber': phoneNumber,
        'createdAt': FieldValue.serverTimestamp(),
      }
      );
    }

    return userCredential;
  } on FirebaseAuthException catch (e) {
    // Handle specific Firebase Auth exceptions if needed here
    print('FirebaseAuthException: ${e.message}');
    rethrow;
  }

  
  //// Inside the HOME//// 
}
  Future<void> signOut() async{
    await firebaseAuth.signOut();
  }

  Future<void> resetPassword({
    required String email,
  }) async{
    await firebaseAuth.sendPasswordResetEmail(email: email);
  }
  Future<void> updateUsername({
    required String username ,
  }) async{
    await currentUser!.updateDisplayName(username);
  }
  Future<void> deleteAccount({
    required String email,
    required String password,
  }) async{
    AuthCredential credential = 
    EmailAuthProvider.credential(email: email, password: password);
    await currentUser!.reauthenticateWithCredential(credential);
    await currentUser!.delete();
    await firebaseAuth.signOut();
  }
  Future<void> resetPasswordFromCurrentPassword({
    required String currentPassword,
    required String newPassword,
    required String email,
  }) async {
    AuthCredential credential =
    EmailAuthProvider.credential(email: email, password: currentPassword);
    await currentUser!.reauthenticateWithCredential(credential);
    await currentUser!.updatePassword(newPassword);
  }
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'App_theme.dart';

class ProfilePage extends StatelessWidget {
  final User? user;
  final String patientName;
  final String phoneNumber;
  final String patientAgeGender;
  final String emergencyContact;
  final String attendingDoctor;
  final String medicalConditions;
  final VoidCallback onEditPressed;

  const ProfilePage({
    super.key,
    required this.user,
    required this.patientName,
    required this.phoneNumber,
    required this.patientAgeGender,
    required this.emergencyContact,
    required this.attendingDoctor,
    required this.medicalConditions,
    required this.onEditPressed,
  });

  @override
  Widget build(BuildContext context) {
    final String email = user?.email ?? 'user@example.com';

    return Container(
      width: double.infinity,
      height: double.infinity,
      color: AppColors.bg,
      child: SafeArea(
        child: SmoothScrollView(
          padding:
              const EdgeInsets.only(top: 70, left: 20, right: 20, bottom: 20),
          child: Column(
            children: [
              // 1. Profile header card
              FadeSlideIn(
                index: 0,
                child: AppCard(
                  lift: false,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 40,
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.person,
                            size: 48, color: AppColors.onPrimary),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        patientName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        style: const TextStyle(
                            color: AppColors.primaryDeep, fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: onEditPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.edit, size: 18),
                        label: const Text('Edit Profile Details'),
                      )
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 2. Personal & medical information
              FadeSlideIn(
                index: 1,
                child: AppCard(
                  lift: false,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Personal & Medical Information',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDeep,
                        ),
                      ),
                      const Divider(color: AppColors.divider, height: 20),
                      _buildPatientInfoRow('Full Name', patientName),
                      const SizedBox(height: 10),
                      _buildPatientInfoRow('Phone Number', phoneNumber),
                      const SizedBox(height: 10),
                      _buildPatientInfoRow('Age / Gender', patientAgeGender),
                      const SizedBox(height: 10),
                      _buildPatientInfoRow(
                          'Emergency Contact', emergencyContact),
                      const SizedBox(height: 10),
                      _buildPatientInfoRow('Doctor', attendingDoctor),
                      const SizedBox(height: 10),
                      _buildPatientInfoRow(
                          'Medical Conditions', medicalConditions),
                    ],
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPatientInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.inkMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
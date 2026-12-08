import 'package:flutter/material.dart';

class TermsAndConditionPage extends StatelessWidget {
  const TermsAndConditionPage({super.key});

  static const Color mint = Color(0xFF91E6C1);
  static const Color mintDark = Color(0xFF1F7A5D);
  static const Color dark = Color(0xFF1F2937);
  static const Color soft = Color(0xFFF5FAF7);
  static const Color card = Colors.white;

  static const List<_Section> _sections = [
    _Section(
      title: '1. Getting Started & Account Eligibility',
      body:
          'Accurate Details: Keep it real. Always provide accurate and truthful information when signing up.\n\n'
          'Age Requirement: You must be of legal age under Philippine law to make transactions here. If you are a minor, you can only use AniMart with the direct permission and supervision of a parent or legal guardian.\n\n'
          'Verification: We may occasionally ask you to verify your identity or details to keep the marketplace safe.\n\n'
          'One Account Per Person: Please don\'t create multiple accounts to dodge rules, bypass restrictions, or hide from past suspensions.',
    ),
    _Section(
      title: '2. How AniMart Works',
      body:
          'We Are a Bridge: AniMart is a venue that connects buyers and sellers. Unless we explicitly state otherwise on a specific listing, we do not own, breed, raise, transport, inspect, or sell any of the animals or items listed.\n\n'
          'No Guarantees: Because items and animals are listed by independent users, we cannot guarantee their health, lineage, quality, exact condition, or legal ownership.\n\n'
          'Do Your Homework: Always do your own research and inspect animals or items carefully before completing a payment or trade.',
    ),
    _Section(
      title: '3. Keeping Your Account Safe',
      body:
          'Protect Your Login: Keep your password safe. You are responsible for everything that happens under your account.\n\n'
          'Alert Us: If you suspect someone else has accessed your account, tell us right away.\n\n'
          'No Selling Accounts: You cannot transfer, rent, or sell your AniMart account to someone else without our permission.',
    ),
    _Section(
      title: '4. Seller Responsibilities',
      body:
          'If you list an item or animal on AniMart, you agree to:\n\n'
          'Legal Ownership: Only list animals or goods you legally own or have explicit authorization to sell.\n\n'
          'Be Honest and Clear: Give accurate descriptions. Do not intentionally hide health issues, injuries, or defects.\n\n'
          'Disclose Key Details: For animals, you must clearly share known information including species, breed, sex, age, and location; health condition, vaccination, and deworming history; and known illnesses, genetic defects, or fertility issues.\n\n'
          'Follow the Law: Obey all local Philippine laws, permit requirements, quarantine rules, and animal welfare standards.\n\n'
          'Care for Your Animals: Treat all animals in your possession humanely and responsibly.',
    ),
    _Section(
      title: '5. Buyer Responsibilities',
      body:
          'When you buy or trade on AniMart, you agree to:\n\n'
          'Review Details: Read listings thoroughly and ask the seller clear questions before committing.\n\n'
          'Verify Requirements: Make sure you are legally allowed to own, transport, or keep the animal or item in your area.\n\n'
          'Understand Living Organisms: Living animals can get stressed or sick during travel or environmental changes. Expect that their condition might shift during transport.\n\n'
          'Provide Proper Care: Once an animal is in your hands, you are responsible for giving it adequate housing, food, biosecurity, and veterinary care.',
    ),
    _Section(
      title: '6. Animal Welfare First',
      body:
          'AniMart has zero tolerance for animal mistreatment.\n\n'
          'Humane Treatment: You must never abuse, neglect, starve, or cause unnecessary pain to any animal.\n\n'
          'Proper Care in Transit: Animals must be housed, handled, and moved safely and humanely.\n\n'
          'Account Action: If we see credible evidence of cruelty, illegal wildlife trading, or neglect, we will immediately take down your listings and suspend your account.',
    ),
    _Section(
      title: '7. Prohibited Items and Listings',
      body:
          'You cannot use AniMart to buy, sell, or trade:\n\n'
          'Stolen goods or illegally acquired animals.\n'
          'Protected, endangered, or illegal wildlife (and wildlife products).\n'
          'Illegal drugs, counterfeit goods, or fake official documents.\n'
          'Weapons, explosives, or illegal substances.\n'
          'Animals or items that require specialized permits you do not have.\n'
          'Anything else that violates Philippine law or poses a severe safety or welfare risk.\n\n'
          'Note: We reserve the right to take down any listing that breaks these rules without prior warning.',
    ),
    _Section(
      title: '8. Veterinary Disclaimer',
      body:
          'Not Medical Advice: Content on AniMart (listings, chat messages, or guides) is not professional veterinary advice.\n\n'
          'No Automatic Health Guarantees: We cannot verify that an animal is 100% disease-free or fertile unless verified by a licensed professional.\n\n'
          'Talk to a Vet: We strongly advise consulting a licensed veterinarian before purchasing an animal or starting any medical treatment.\n\n'
          'Follow Drug Laws: Selling or administering controlled veterinary medicines must fully comply with Philippine regulations.',
    ),
    _Section(
      title: '9. Listing Standards & Media',
      body:
          'Listing Details: Make sure your post includes real photos, species, breed, age, sex, price, location, and key health/vaccination notes.\n\n'
          'Use Genuine Photos: Upload real, clear photos of the actual animal or item you are selling.\n\n'
          'No Stolen Content: Do not use photos owned by others or edit pictures in a way that tricks buyers.',
    ),
    _Section(
      title: '10. Pricing & Payments',
      body:
          'Clear Prices: Sellers set their own prices. Unless explicitly mentioned, listed prices usually do not include delivery, taxes, health certificates, or local travel permits.\n\n'
          'Secure Payment Practices: Only use payment options supported or recommended by AniMart.\n\n'
          'Stay Vigilant: Be extra careful when making payments outside our recognized channels. Report any suspicious requests right away.',
    ),
    _Section(
      title: '11. Anti-Fraud Policy',
      body:
          'We want AniMart to be safe for everyone.\n\n'
          'No Scams: Fake receipts, impersonation, phishing, or misleading descriptions will result in an immediate and permanent ban.\n\n'
          'Monitoring: We use automated systems and manual checks to catch fraud early. We may freeze accounts or hold transactions briefly while checking out suspicious activity.\n\n'
          'Legal Cooperation: We will report severe fraud or criminal activity to law enforcement.',
    ),
    _Section(
      title: '12. Chat and Community Rules',
      body:
          'Be Respectful: Use our messaging system to communicate politely. Threats, harassment, spam, and abusive language are forbidden.\n\n'
          'Platform Safety: Don\'t use the chat to arrange illegal sales or manipulate the platform\'s features.\n\n'
          'Monitoring for Safety: We may review messages if a dispute is filed or to investigate fraud, always in line with privacy laws.',
    ),
    _Section(
      title: '13. Transport and Logistics',
      body:
          'Permits Matter: Moving live animals requires proper transport permits, veterinary certificates, and legal compliance. Sellers and buyers are responsible for getting these ready.\n\n'
          'Safe Handling: Never ship or transport an animal in a crowded, hot, or dangerous setup.\n\n'
          'Transit Liability: Unless AniMart itself handles the shipping under a separate agreement, we are not liable for animal health, stress, or loss during transport.',
    ),
    _Section(
      title: '14. Refunds, Disputes, and Reviews',
      body:
          'Living Animals Policy: Because animals are living beings, standard return policies for manufactured products do not always apply. Inspect animals immediately upon arrival.\n\n'
          'Dispute Assistance: If a deal goes wrong, buyers and sellers should try to work it out first. If needed, AniMart can jump in to review messages, photos, receipts, or vet records to help resolve the issue.\n\n'
          'Honest Reviews: Ratings and reviews must reflect real experiences. Fake or blackmail-driven reviews will be deleted.',
    ),
    _Section(
      title: '15. Privacy & Intellectual Property',
      body:
          'Data Protection: We collect and store personal data strictly to run our platform and keep transactions safe, following Philippine data privacy laws. Read our Privacy Policy to learn more.\n\n'
          'Your Content: You keep ownership of photos and text you post, but you give us permission to display them on AniMart to promote your listing and run our platform.\n\n'
          'Our Brand: The AniMart name, logo, site design, and code belong to us. Please do not copy or use them without permission.',
    ),
    _Section(
      title: '16. Account Suspension and Updates',
      body:
          'Violations: We may restrict or close your account if you break these rules, engage in fraud, abuse animals, or post dangerous items.\n\n'
          'Term Changes: We may update these Terms as our platform grows. If you keep using AniMart after changes are published, it means you accept the updated Terms.',
    ),
    _Section(
      title: '17. Governing Law',
      body:
          'These Terms are governed by the laws of the Republic of the Philippines. Any formal legal proceedings will be handled by the local court of appropriate jurisdiction.',
    ),
    _Section(
      title: '18. Contact Us',
      body:
          'Have questions, reports, or need support? Reach out to us:\n\n'
          'Email: nathanielancheta787@gmail.com\n'
          'Phone: 09956309341\n'
          'Address: San Francisco Norte, Sudipen, La Union',
    ),
    _Section(
      title: '19. Confirmation',
      body:
          'By creating an account or using AniMart, you confirm that you have read, understood, and agreed to these Terms and Conditions.\n\n'
          'I have read and agree to AniMart\'s Terms and Conditions.\n'
          'I understand that AniMart is a marketplace connecting independent buyers and sellers.\n'
          'I agree to follow Philippine laws, local animal welfare standards, and AniMart\'s safety policies.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: soft,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: dark,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Terms & Privacy',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: mint.withOpacity(0.22)),
                  boxShadow: [
                    BoxShadow(
                      color: mint.withOpacity(0.10),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: mint.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'ANIMART',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: mintDark,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'TERMS AND CONDITIONS',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: dark,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Effective Date: September 09, 2026',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Welcome to AniMart! We are an online marketplace built to help you connect with others to buy, sell, and trade livestock, pets, agricultural products, and related supplies.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.black87,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              for (final section in _sections) ...[
                _PolicyCard(section: section),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.black.withOpacity(0.06)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: dark,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      'AniMart collects personal data such as your name, email, phone number, address, ID verification details, marketplace activity, and device notification data to operate the app safely and provide relevant marketplace services. We do not sell or share your personal data for marketing purposes. Your ID information is only reviewed for verification and security, while other users can see only the information needed to transact safely.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.black87,
                        height: 1.65,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section {
  final String title;
  final String body;

  const _Section({required this.title, required this.body});
}

class _PolicyCard extends StatelessWidget {
  final _Section section;

  const _PolicyCard({required this.section});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            section.body,
            style: const TextStyle(
              fontSize: 13.3,
              color: Colors.black87,
              height: 1.65,
            ),
          ),
        ],
      ),
    );
  }
}

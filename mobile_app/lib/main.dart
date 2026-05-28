import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:local_auth/local_auth.dart';
import 'package:pinput/pinput.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://usddkyrzijuokrtjerlk.supabase.co',
    anonKey: 'sb_publishable_cF4rrLdG5GHdwGxTb1RTZg_V59JF4J4',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        primaryColor: const Color(0xFF00C853),
        scaffoldBackgroundColor: const Color(0xFF0B0B0B),
        textTheme: GoogleFonts.plusJakartaSansTextTheme(ThemeData.dark().textTheme),
      ),
      // Cek Sesi: Jika sudah login Google, arahkan ke Lock Screen (PIN)
      home: Supabase.instance.client.auth.currentSession == null 
          ? const LoginPage() 
          : const SecurityLockScreen(),
    );
  }
}

// --- 1. HALAMAN LOGIN GOOGLE ---
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _loading = false;

  Future<void> _signInWithGoogle() async {
    setState(() => _loading = true);
    try {
      // PENTING: Masukkan Client ID WEB Anda di sini agar sinkron dengan Supabase
      final googleSignIn = GoogleSignIn(serverClientId: 'CLIENT_ID_WEB_ANDA_DARI_GOOGLE_CONSOLE');
      final googleUser = await googleSignIn.signIn();
      final googleAuth = await googleUser!.authentication;

      await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: googleAuth.idToken!,
        accessToken: googleAuth.accessToken!,
      );

      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SecurityLockScreen()));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Login Gagal: $e")));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(40.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.account_balance_wallet, size: 80, color: Color(0xFF00C853)),
              const SizedBox(height: 20),
              const Text("Smart Finance", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              const Text("Data Tersinkronisasi Global", style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 60),
              _loading 
                ? const CircularProgressIndicator() 
                : ElevatedButton.icon(
                    onPressed: _signInWithGoogle,
                    icon: const Icon(Icons.login, color: Colors.black),
                    label: const Text("Lanjutkan dengan Google", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 55),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 2. HALAMAN LOCK SCREEN (PIN & BIOMETRIC) ---
class SecurityLockScreen extends StatefulWidget {
  const SecurityLockScreen({super.key});
  @override
  State<SecurityLockScreen> createState() => _SecurityLockScreenState();
}

class _SecurityLockScreenState extends State<SecurityLockScreen> {
  final LocalAuthentication auth = LocalAuthentication();
  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    try {
      bool canCheck = await auth.canCheckBiometrics;
      if (canCheck) {
        bool authenticated = await auth.authenticate(
          localizedReason: 'Gunakan Sidik Jari untuk mengakses dompet',
          options: const AuthenticationOptions(biometricOnly: true),
        );
        if (authenticated) _goDashboard();
      }
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  void _goDashboard() {
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text("Security Lock", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF00C853))),
            const SizedBox(height: 10),
            const Text("Masukkan PIN untuk melanjutkan", style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 40),
            Pinput(
              length: 6,
              obscureText: true,
              onCompleted: (pin) async {
                // Login PIN sederhana: jika belum set PIN di DB, izinkan masuk
                final res = await supabase.from('profiles').select('pin_code').single();
                if (res['pin_code'] == pin || res['pin_code'] == null) {
                  _goDashboard();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("PIN Salah!")));
                }
              },
            ),
            const SizedBox(height: 40),
            IconButton(
              icon: const Icon(Icons.fingerprint, size: 60, color: Color(0xFF00C853)),
              onPressed: _checkBiometric,
            )
          ],
        ),
      ),
    );
  }
}

// --- 3. DASHBOARD PAGE ---
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final supabase = Supabase.instance.client;

  Stream<List<Map<String, dynamic>>> get _walletStream {
    final uid = supabase.auth.currentUser?.id;
    return uid == null ? const Stream.empty() : supabase.from('wallets').stream(primaryKey: ['id']).eq('user_id', uid);
  }

  Stream<List<Map<String, dynamic>>> get _assetStream {
    final uid = supabase.auth.currentUser?.id;
    return uid == null ? const Stream.empty() : supabase.from('assets').stream(primaryKey: ['id']).eq('user_id', uid);
  }

  Stream<List<Map<String, dynamic>>> get _debtStream {
    final uid = supabase.auth.currentUser?.id;
    return uid == null ? const Stream.empty() : supabase.from('liabilities').stream(primaryKey: ['id']).eq('user_id', uid);
  }

  String formatCurrency(num amount) => NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0).format(amount);

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            floating: true,
            backgroundColor: const Color(0xFF0B0B0B),
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Halo, ${user?.userMetadata?['full_name'] ?? 'User'}", style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const Text("Kesehatan Finansial", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
            actions: [
              IconButton(onPressed: () async {
                await supabase.auth.signOut();
                // PERBAIKAN: Navigasi ke LoginPage, bukan AuthPage
                if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
              }, icon: const Icon(Icons.logout_rounded, size: 20))
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _walletStream,
                builder: (context, walletSnap) {
                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _assetStream,
                    builder: (context, assetSnap) {
                      return StreamBuilder<List<Map<String, dynamic>>>(
                        stream: _debtStream,
                        builder: (context, debtSnap) {
                          final wTotal = (walletSnap.data ?? []).fold(0.0, (sum, e) => sum + (e['balance'] as num));
                          final aTotal = (assetSnap.data ?? []).fold(0.0, (sum, e) => sum + (e['current_value'] as num));
                          final dTotal = (debtSnap.data ?? []).fold(0.0, (sum, e) => sum + (e['remaining_debt'] as num));
                          final netWorth = (wTotal + aTotal) - dTotal;
                          return _buildNetWorthCard(netWorth.toInt(), aTotal.toInt(), dTotal.toInt());
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: GridStatsSection())),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text("My Wallets", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Text("See All", style: TextStyle(color: Color(0xFF00C853))),
              ]),
            ),
          ),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _walletStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
              final wallets = snapshot.data!;
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final w = wallets[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(20)),
                        child: ListTile(
                          title: Text(w['name']),
                          trailing: Text(formatCurrency(w['balance']), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00C853))),
                        ),
                      );
                    },
                    childCount: wallets.length,
                  ),
                ),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF00C853), 
        onPressed: _showAddForm, 
        child: const Icon(Icons.add, color: Colors.black, size: 30)
      ),
    );
  }

  Widget _buildNetWorthCard(int total, int assets, int debts) {
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF00C853), Color(0xFF007E33)]), 
        borderRadius: BorderRadius.circular(30)
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text("Total Net Worth", style: TextStyle(color: Colors.white70, fontSize: 13)),
        const SizedBox(height: 8),
        Text(formatCurrency(total), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          MiniStat(label: "Aset", val: formatCurrency(assets)), 
          MiniStat(label: "Hutang", val: formatCurrency(debts)),
        ])
      ]),
    );
  }

  void _showAddForm() {
    final amountCont = TextEditingController();
    String type = 'expense';
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) => StatefulBuilder(builder: (context, setModalState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 25, right: 25, top: 25),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text("Tambah Transaksi", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          TextField(controller: amountCont, keyboardType: TextInputType.number, autofocus: true, 
                    style: const TextStyle(fontSize: 30, color: Color(0xFF00C853)), decoration: const InputDecoration(prefixText: "Rp ", border: InputBorder.none)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: ElevatedButton(onPressed: () => setModalState(() => type = 'expense'), 
                     style: ElevatedButton.styleFrom(backgroundColor: type == 'expense' ? Colors.red : Colors.grey), child: const Text("Pengeluaran"))),
            const SizedBox(width: 10),
            Expanded(child: ElevatedButton(onPressed: () => setModalState(() => type = 'income'), 
                     style: ElevatedButton.styleFrom(backgroundColor: type == 'income' ? Colors.green : Colors.grey), child: const Text("Pemasukan"))),
          ]),
          const SizedBox(height: 30),
          ElevatedButton(
            onPressed: () async {
              final user = supabase.auth.currentUser;
              final amountStr = amountCont.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (amountStr.isEmpty) return;
              final amount = int.parse(amountStr);
              var wallet = await supabase.from('wallets').select().eq('user_id', user!.id).maybeSingle();
              String? wId;
              if (wallet == null) {
                final newW = await supabase.from('wallets').insert({'user_id': user.id, 'name': 'Utama', 'balance': 0}).select().single();
                wId = newW['id'];
              } else { wId = wallet['id']; }
              await supabase.from('transactions').insert({'user_id': user.id, 'wallet_id': wId, 'amount': amount, 'type': type});
              if (mounted) Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00C853), minimumSize: const Size(double.infinity, 50)),
            child: const Text("SIMPAN", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 30),
        ]),
      )),
    );
  }
}

// --- WIDGET TAMBAHAN ---
class GridStatsSection extends StatelessWidget {
  const GridStatsSection({super.key});
  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2, crossAxisSpacing: 15, mainAxisSpacing: 15, childAspectRatio: 1.6,
      children: [
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AssetLiabilityPage())),
          child: const StatCard(title: "Assets", val: "Manage >", icon: Icons.account_balance_wallet, color: Colors.blueAccent),
        ),
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AssetLiabilityPage())),
          child: const StatCard(title: "Debt", val: "Manage >", icon: Icons.credit_card, color: Colors.orangeAccent),
        ),
        const StatCard(title: "Income", val: "Live", icon: Icons.trending_up, color: Colors.greenAccent),
        const StatCard(title: "Expenses", val: "Live", icon: Icons.trending_down, color: Colors.redAccent),
      ],
    );
  }
}

class StatCard extends StatelessWidget {
  final String title, val; final IconData icon; final Color color;
  const StatCard({super.key, required this.title, required this.val, required this.icon, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Icon(icon, color: color, size: 18),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Colors.grey, fontSize: 11)),
          Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        ])
      ]),
    );
  }
}

class MiniStat extends StatelessWidget {
  final String label, val;
  const MiniStat({super.key, required this.label, required this.val});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
    ]);
  }
}

class AssetLiabilityPage extends StatefulWidget {
  const AssetLiabilityPage({super.key});
  @override
  State<AssetLiabilityPage> createState() => _AssetLiabilityPageState();
}

class _AssetLiabilityPageState extends State<AssetLiabilityPage> {
  final supabase = Supabase.instance.client;

  Future<void> _addItem(String table, String name, int value) async {
    final uid = supabase.auth.currentUser!.id;
    final column = table == 'assets' ? 'current_value' : 'remaining_debt';
    await supabase.from(table).insert({'user_id': uid, 'name': name, column: value});
  }

  void _showForm(bool isAsset) {
    final nameCont = TextEditingController();
    final valCont = TextEditingController();
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: const Color(0xFF1A1A1A),
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 25, right: 25, top: 25),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(isAsset ? "Tambah Aset" : "Tambah Hutang", style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          TextField(controller: nameCont, decoration: const InputDecoration(labelText: "Nama", border: OutlineInputBorder())),
          const SizedBox(height: 15),
          TextField(controller: valCont, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "Nilai (Rp)", border: OutlineInputBorder())),
          const SizedBox(height: 30),
          ElevatedButton(
            onPressed: () {
              _addItem(isAsset ? 'assets' : 'liabilities', nameCont.text, int.parse(valCont.text));
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00C853), minimumSize: const Size(double.infinity, 50)),
            child: const Text("SIMPAN", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 30),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = supabase.auth.currentUser!.id;
    return Scaffold(
      appBar: AppBar(title: const Text("Inventory & Debt"), backgroundColor: Colors.transparent),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          _buildList("Assets", supabase.from('assets').stream(primaryKey: ['id']).eq('user_id', uid), true),
          const SizedBox(height: 30),
          _buildList("Liabilities", supabase.from('liabilities').stream(primaryKey: ['id']).eq('user_id', uid), false),
        ]),
      ),
    );
  }

  Widget _buildList(String title, Stream<List<Map<String, dynamic>>> stream, bool isAsset) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        IconButton(onPressed: () => _showForm(isAsset), icon: const Icon(Icons.add_circle, color: Color(0xFF00C853))),
      ]),
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox();
          final items = snapshot.data!;
          return ListView.builder(
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              final val = isAsset ? item['current_value'] : item['remaining_debt'];
              return ListTile(
                title: Text(item['name']),
                trailing: Text("Rp ${val.toString()}", style: TextStyle(color: isAsset ? Colors.white : Colors.redAccent)),
              );
            },
          );
        },
      )
    ]);
  }
}
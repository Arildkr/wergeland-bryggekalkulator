import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/batch.dart';
import '../providers/batch_provider.dart';
import '../theme.dart';
import '../widgets/calc_card.dart';
import 'abv_screen.dart';
import 'batch_screen.dart';
import 'brew_screen.dart';
import 'water_screen.dart';
import 'sugar_screen.dart';
import 'spirit_screen.dart';
import 'emergency_screen.dart';
import 'converter_screen.dart';
import 'carbonation_screen.dart';
import 'ibu_screen.dart';
import 'pitch_screen.dart';
import 'water_salt_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final brew = context.watch<BatchProvider>().active;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 170,
            floating: false,
            pinned: true,
            backgroundColor: AppTheme.background,
            flexibleSpace: FlexibleSpaceBar(
              background: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/images/logo.jpg',
                        height: 85,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Container(
                          height: 85,
                          width: 85,
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceVariant,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.sports_bar,
                              size: 48, color: AppTheme.amber),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Wergeland bryggekalkulator',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _Section('BRYGGET DITT'),
                if (brew == null)
                  CalcCard(
                    title: 'Nytt brygg',
                    subtitle:
                        'Tallene følger med til kalkulatorene, timeren og loggen',
                    icon: Icons.add,
                    iconColor: AppTheme.amber,
                    onTap: () => newBrew(context),
                  )
                else
                  CalcCard(
                    title: brew.name,
                    subtitle: [
                      phaseName(brew),
                      if (brew.volumeL != null)
                        '${formatNumber(brew.volumeL!)} L',
                      'OG ${brew.og.toStringAsFixed(3)}',
                    ].join(' · '),
                    icon: Icons.sports_bar_outlined,
                    iconColor: AppTheme.amber,
                    onTap: () => openBrew(context, brew.id),
                  ),
                _Section('KALKULATORER'),
                CalcCard(
                  title: 'ABV-kalkulator',
                  subtitle:
                      'Alkoholprosent fra OG og FG — også med refraktometer',
                  icon: Icons.percent,
                  iconColor: AppTheme.amber,
                  onTap: () => _push(context, const AbvScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'Meskevann og skyllevann',
                  subtitle: 'Beregn vannmengder til bryggingen',
                  icon: Icons.water_drop_outlined,
                  iconColor: Color(0xFF4FC3F7),
                  onTap: () => _push(context, const WaterScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'Karbonering',
                  subtitle: 'Trykk på fat · Sukker på flaske',
                  icon: Icons.bubble_chart_outlined,
                  iconColor: Color(0xFF80DEEA),
                  onTap: () => _push(context, const CarbonationScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'IBU-kalkulator',
                  subtitle: 'Humlebitterhet · Tinseth · Whirlpool IBU · BU:GU',
                  icon: Icons.grass_outlined,
                  iconColor: Color(0xFF80CBC4),
                  onTap: () => _push(context, const IbuScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'Gjærmengde',
                  subtitle: 'Nødvendige gjærceller · Ale · Lager · Kveik',
                  icon: Icons.bubble_chart_outlined,
                  iconColor: Color(0xFFFFB74D),
                  onTap: () => _push(context, const PitchScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'Vannjustering',
                  subtitle: 'Salter · Springvann eller RO · SO₄:Cl-balanse',
                  icon: Icons.science_outlined,
                  iconColor: Color(0xFF4FC3F7),
                  onTap: () => _push(context, const WaterSaltScreen()),
                ),
                _Section('TILSETNINGER'),
                CalcCard(
                  title: 'ABV fra sukker',
                  subtitle: 'Alkoholøkning ved tilsatt sukker',
                  icon: Icons.science_outlined,
                  iconColor: Color(0xFFFFB74D),
                  onTap: () => _push(context, const SugarScreen()),
                ),
                const SizedBox(height: 10),
                CalcCard(
                  title: 'ABV fra sprit',
                  subtitle: 'Ny alkoholprosent etter tilsatt sprit',
                  icon: Icons.local_bar_outlined,
                  iconColor: Color(0xFFCE93D8),
                  onTap: () => _push(context, const SpiritScreen()),
                ),
                _Section('NØDHJELP'),
                CalcCard(
                  title: 'Nødhjelp',
                  subtitle:
                      'For lav OG · Strikevann · Hydrometer i varm vørter',
                  icon: Icons.bolt,
                  iconColor: Color(0xFFFF8A65),
                  onTap: () => _push(context, const EmergencyScreen()),
                ),
                _Section('VERKTØY'),
                CalcCard(
                  title: 'Enhetskonverterer',
                  subtitle: 'Volum · Vekt · Temperatur til og fra amerikanske mål',
                  icon: Icons.swap_horiz,
                  iconColor: Color(0xFF81C784),
                  onTap: () => _push(context, const ConverterScreen()),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => screen));
  }
}

class _Section extends StatelessWidget {
  final String title;

  const _Section(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 11,
          letterSpacing: 1.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

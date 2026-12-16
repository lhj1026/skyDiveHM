import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: CardPage()));
class CardPage extends StatefulWidget {
  const CardPage({super.key});
  @override
  State<CardPage> createState() => _CardState();
}
class _CardState extends State<CardPage> {
  bool flip = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff143e35),
    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('Flutter', style: TextStyle(color: Color(0xffc4f589), fontSize: 18)),
      GestureDetector(
        onTap: () => setState(() => flip = !flip),
        child: Padding(padding: const EdgeInsets.all(12), child: Text(flip ? '2638' : '7514',
          key: const ValueKey('sky-inner'),
          style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.bold)))),
      const Text('Tap code to change', style: TextStyle(color: Colors.white, fontSize: 14))
    ])));
}

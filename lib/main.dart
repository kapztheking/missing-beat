import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config.dart';
import 'engine.dart';
import 'local_store.dart';
import 'music.dart';
import 'online.dart';
import 'profile.dart';
import 'daily.dart';
void main()=>runApp(const MissingBeat());
class MissingBeat extends StatelessWidget {
 const MissingBeat({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(title:'Missing Beat',theme:ThemeData.dark(useMaterial3:true).copyWith(scaffoldBackgroundColor:const Color(0xff100b25),colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xffa855f7),brightness:Brightness.dark)),home:const Arena());
}
class Arena extends StatefulWidget {const Arena({super.key});@override State<Arena> createState()=>_ArenaState();}
class _ArenaState extends State<Arena> with WidgetsBindingObserver {Game? game;Timer? timer;String category='All';Difficulty difficulty=Difficulty.hard;final answer=TextEditingController();
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);GameMusic.instance.prepare();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed)GameMusic.instance.resume();else GameMusic.instance.pause();}
 bool saved=false;
 void start(Mode mode){timer?.cancel();answer.clear();saved=false;GameMusic.instance.play(rush:mode==Mode.rush);setState(()=>game=Game(mode,category:category,difficulty:difficulty));timer=Timer.periodic(const Duration(seconds:1),(_){if(!mounted||game==null)return;final before=game!.ended;setState(()=>game?.tick());if(!before&&game!.ended){_saveResult();}if(game?.ended??true)timer?.cancel();});}
 void feel(bool ok){if(!GameMusic.instance.sfxOn)return;HapticFeedback.mediumImpact();SystemSound.play(ok?SystemSoundType.click:SystemSoundType.alert);GameMusic.instance.duck();}
 Future<void> _saveResult() async {if(saved||game==null)return;saved=true;final g=game!;final xp=g.mode==Mode.duel?(g.scores[0]>g.scores[1]?g.scores[0]:g.scores[1]):g.scores[0];final detail=g.mode==Mode.duel?'${g.scores[0]} / ${g.scores[1]}':'${g.scores[0]} pts';await LocalProfile.record(switch(g.mode){Mode.solo=>'Solo',Mode.duel=>'Local battle',Mode.hangman=>'Hangman',Mode.rush=>'Rush'},detail,xp,streak:g.streak,correct:g.hits,attempts:g.attempts);}
 void home(){timer?.cancel();setState(()=>game=null);GameMusic.instance.play();}
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);timer?.cancel();answer.dispose();super.dispose();}
 @override Widget build(BuildContext context){final g=game;return Listener(behavior:HitTestBehavior.translucent,onPointerDown:(_){GameMusic.instance.play(rush:game?.mode==Mode.rush);},child:Scaffold(appBar:AppBar(title:const Text('MISSING BEAT ♫'),actions:[IconButton(tooltip:GameMusic.instance.sfxOn?'Effects on':'Effects off',onPressed:() async {await GameMusic.instance.toggleSfx();if(mounted)setState((){});},icon:Icon(GameMusic.instance.sfxOn?Icons.graphic_eq:Icons.volume_off)),IconButton(tooltip:GameMusic.instance.musicOn?'Music on':'Music off',onPressed:() async {await GameMusic.instance.toggleMusic(rush:game?.mode==Mode.rush);if(mounted)setState((){});},icon:Icon(GameMusic.instance.musicOn?Icons.queue_music:Icons.music_off))],leading:g==null?null:IconButton(onPressed:home,icon:const Icon(Icons.home))),body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:560),child:ListView(padding:const EdgeInsets.fromLTRB(10,12,10,12),shrinkWrap:true,children:g==null?[
 Image.asset('assets/brand/wordmark.png',height:84,fit:BoxFit.contain),const SizedBox(height:12),const Text('Know your music?',style:TextStyle(fontSize:32,fontWeight:FontWeight.bold)),const Text('Find the missing word. Beat the clock.'),const Text('iPhone silent switch can mute the music.',style:TextStyle(fontSize:13)),const SizedBox(height:24),Padding(padding:const EdgeInsets.symmetric(vertical:6),child:FilledButton(style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(56),backgroundColor:const Color(0xffc026d3)),onPressed:()=>start(Mode.rush),child:const Padding(padding:EdgeInsets.all(14),child:Text('Rush · 60 seconds',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800))))),for(final m in [Mode.solo,Mode.duel,Mode.hangman]) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:FilledButton(style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(48)),onPressed:()=>start(m),child:Padding(padding:const EdgeInsets.all(12),child:Text(switch(m){Mode.solo=>'Solo challenge',Mode.duel=>'Local head-to-head',Mode.hangman=>'Classic Hangman',Mode.rush=>'Rush · 60 seconds'})))),DropdownButton<String>(value:category,isExpanded:true,items:['All','Classics','90s & 00s','Modern'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>category=v!)),DropdownButton<Difficulty>(value:difficulty,isExpanded:true,items:const [DropdownMenuItem(value:Difficulty.easy,child:Text('Easy · multiple choice')),DropdownMenuItem(value:Difficulty.hard,child:Text('Hard · type the word'))],onChanged:(v)=>setState(()=>difficulty=v!)),FilledButton(onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>const DailyPage())),child:const Text('Daily challenge')),OutlinedButton(onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>const ProfilePage())),child:Text(gameApiEnabled?'Profile & leaderboard':'Profile · saved on this iPhone')),FilledButton(onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>gameApiEnabled?const OnlineArena():const ComingSoon(title:'Online battle',body:'Ranked matches and online rooms are coming soon. Solo, local battle, hangman, and the daily challenge work on this iPhone.'))),child:Text(gameApiEnabled?'Online battle':'Online battle · coming soon'))
 ]:g.ended?[Text(g.result,style:const TextStyle(fontSize:32)),Text('Score: ${g.scores[0]}${g.mode==Mode.duel?' / ${g.scores[1]}':''}'),FilledButton(onPressed:()=>start(g.mode),child:const Text('Play again')),TextButton(onPressed:home,child:const Text('Main menu'))]:[
 Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text(g.mode==Mode.duel?'Player ${g.active+1}':'Score ${g.scores[0]}'),Text(g.mode==Mode.hangman?'Lives ${6-g.misses}':'${g.clocks[g.active]}s',style:const TextStyle(fontSize:28))]),if(g.mode==Mode.duel)Text('P1: ${g.clocks[0]}s • P2: ${g.clocks[1]}s'),Text('Streak ${g.streak}'),const SizedBox(height:8),Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[Text(g.song.category),const SizedBox(height:8),Text(g.song.clue,textAlign:TextAlign.center,style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold)),Text(g.mask,style:const TextStyle(fontSize:22,color:Colors.purpleAccent)),Text(g.song.artist)]))),Text(g.message,textAlign:TextAlign.center),const SizedBox(height:8),if(g.difficulty==Difficulty.easy&&g.mode!=Mode.hangman) Wrap(spacing:8,runSpacing:8,children:g.choices().map((choice)=>FilledButton(style:FilledButton.styleFrom(minimumSize:const Size(44,48)),onPressed:(){final ok=g.submit(choice);feel(ok);setState((){});},child:Text(choice))).toList()) else if(g.mode!=Mode.hangman) TextField(controller:answer,decoration:const InputDecoration(labelText:'Missing word',border:OutlineInputBorder()),onSubmitted:(v){final ok=g.submit(v);feel(ok);answer.clear();setState((){});}),if(g.difficulty==Difficulty.hard&&g.mode!=Mode.hangman) FilledButton(style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(48)),onPressed:(){final ok=g.submit(answer.text);feel(ok);answer.clear();setState((){});},child:const Text('Submit')),LetterKeys(guessed:(c)=>g.guessed.contains(c),onLetter:(c){g.letter(c);feel(g.message.startsWith('Correct'));setState((){});}),const SizedBox(height:12),Row(children:[Expanded(child:OutlinedButton(style:OutlinedButton.styleFrom(minimumSize:const Size(44,48)),onPressed:g.hints==0||g.mode==Mode.duel?null:(){g.hint();feel(g.message.startsWith('Correct'));setState((){});},child:Text('Hint (${g.hints})'))),const SizedBox(width:8),Expanded(child:OutlinedButton(style:OutlinedButton.styleFrom(minimumSize:const Size(44,48)),onPressed:()=>setState(g.pass),child:const Text('Pass')))]),if(g.message.startsWith('Correct')) const Text('♫ ♪ ♫',textAlign:TextAlign.center,style:TextStyle(fontSize:28,color:Color(0xffe6baff)))]))))));}
}

class LetterKeys extends StatelessWidget {
  static const rows = [
    ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
    ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
    ['Z', 'X', 'C', 'V', 'B', 'N', 'M'],
  ];
  final bool Function(String letter) guessed;
  final void Function(String letter) onLetter;
  const LetterKeys({super.key, required this.guessed, required this.onLetter});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 4.0;
      const columns = 10;
      final keyWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final compact = MediaQuery.sizeOf(context).height <= 640;
      final keyHeight = compact ? 46.0 : 52.0;
      final fontSize = keyWidth < 30 ? 16.0 : (keyHeight >= 50 ? 20.0 : 18.0);
      Widget key(String letter) {
        return SizedBox(
          width: keyWidth,
          height: keyHeight,
          child: OutlinedButton(
            key: ValueKey('letter-$letter'),
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size(keyWidth, keyHeight),
              maximumSize: Size(keyWidth, keyHeight),
              fixedSize: Size(keyWidth, keyHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
            ),
            onPressed: guessed(letter) ? null : () => onLetter(letter),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(letter)),
          ),
        );
      }
      return Column(
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < rows[r].length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  key(rows[r][i]),
                ],
              ],
            ),
          ],
        ],
      );
    });
  }
}

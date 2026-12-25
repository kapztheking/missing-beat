import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config.dart';
import 'profile.dart';

class OnlineArena extends StatefulWidget {
  const OnlineArena({super.key});
  @override State<OnlineArena> createState()=>_OnlineArenaState();
}
class _OnlineArenaState extends State<OnlineArena> {
  final code=TextEditingController(), answer=TextEditingController();
  final client=HttpClient()..connectionTimeout=const Duration(seconds:5);
  static const base=gameApi;
  String? id,token; int player=0; Map<String,dynamic>? state;
  bool searching=false; bool busy=false; String error=''; Timer? timer;
  Future<Map<String,dynamic>> request(String path,{Map<String,dynamic>? body}) async {
    final req=await client.openUrl(body==null?'GET':'POST',Uri.parse('$base$path')).timeout(const Duration(seconds:6));
    final auth=token??await Identity.token();
    if(auth!=null)req.headers.set('Authorization','Bearer $auth');
    if(body!=null){req.headers.contentType=ContentType.json;req.write(jsonEncode(body));}
    final res=await req.close().timeout(const Duration(seconds:6));
    final data=jsonDecode(await res.transform(utf8.decoder).join().timeout(const Duration(seconds:6))) as Map<String,dynamic>;
    if(res.statusCode>=400)throw Exception(data['error']??'Request failed');
    return data;
  }
  Future<void> run(Future<void> Function() action) async {
    if(busy||!mounted)return;setState((){busy=true;error='';});
    try{await action();}catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> refresh() async {final data=await request('/rooms/$id');if(mounted)setState(()=>state=data);}
  Future<void> connect(bool join)=>run(()async{
    final room=code.text.trim().toLowerCase();
    if(join&&!RegExp(r'^[a-f0-9-]{36}$').hasMatch(room))throw Exception('Enter the full invitation code');
    final data=await request(join?'/rooms/$room/join':'/rooms',body:{});
    if(!mounted)return;setState((){id=data['id'];token=data['token'];player=data['player'];});
    timer=Timer.periodic(const Duration(milliseconds:750),(_){if(state?['winner']==null)run(refresh);});
    await refresh();
  });
  Future<void> ranked()=>run(()async{
    final data=await request('/matchmaking',body:{});
    if(!mounted)return;
    if(data['waiting']==true){setState(()=>searching=true);timer??=Timer.periodic(const Duration(seconds:2),(_)=>ranked());return;}
    timer?.cancel();setState((){searching=false;id=data['id'];token=data['token'];player=data['player'];});
    timer=Timer.periodic(const Duration(milliseconds:750),(_){if(state?['winner']==null)run(refresh);});await refresh();
  });
  Future<void> cancelSearch()=>run(()async{await request('/matchmaking',body:{'cancel':true});timer?.cancel();timer=null;if(mounted)setState(()=>searching=false);});
  Future<void> act(String action)=>run(()async{
    final data=await request('/rooms/$id/act',body:{'action':action,'value':answer.text,'revision':state?['revision']});
    if(mounted)setState((){state=data;answer.clear();});
  });
  @override void dispose(){timer?.cancel();client.close(force:true);code.dispose();answer.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final s=state,q=s?['question'] as Map<String,dynamic>?;
    final active=s?['active']==player, winner=s?['winner'];
    final clocks=s?['clocks'] as List?;
    if(!gameApiEnabled) return const ComingSoon(title:'Online battle',body:'Ranked matches and online rooms are coming soon. Solo, local battle for 2 to 8 players, hangman, and the daily challenge work on this iPhone.');
    return Scaffold(appBar:AppBar(title:const Text('Online battle')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
      if(id==null&&searching)...[const Text('Finding an opponent…'),const LinearProgressIndicator(),OutlinedButton(onPressed:busy?null:cancelSearch,child:const Text('Cancel search'))] else if(id==null)...[FilledButton(onPressed:busy?null:ranked,child:const Text('Find ranked opponent')),const Text('Challenge a friend',style:TextStyle(fontSize:30,fontWeight:FontWeight.bold)),FilledButton(onPressed:busy?null:()=>connect(false),child:const Text('Create room')),TextField(controller:code,decoration:const InputDecoration(labelText:'Invitation code')),OutlinedButton(onPressed:busy?null:()=>connect(true),child:const Text('Join room'))]
      else ...[SelectableText('Room: $id'),TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:id!)),child:const Text('Copy invitation code')),
      if(q==null)const Text('Waiting for opponent…') else ...[
        Row(mainAxisAlignment:MainAxisAlignment.spaceAround,children:[for(var i=0;i<2;i++) Column(children:[Text(i==player?'YOU':'OPPONENT'),Text('${((clocks![i] as num)/1000).ceil()}s',style:const TextStyle(fontSize:32)),Text('Score: ${s!["scores"][i]}')])]),
        if(winner!=null)Text(winner==player?'YOU WIN!':'Opponent wins',style:const TextStyle(fontSize:32)) else ...[
          Text(active?'YOUR TURN':'Opponent’s turn',textAlign:TextAlign.center),Card(child:Padding(padding:const EdgeInsets.all(24),child:Column(children:[Text('${q['category']}'),Text('${q['clue']}',style:const TextStyle(fontSize:28),textAlign:TextAlign.center),Text('${q['artist']}')]))),
          TextField(controller:answer,enabled:active,decoration:const InputDecoration(labelText:'Missing word'),onSubmitted:(_){if(active&&!busy)act('answer');}),FilledButton(onPressed:active&&!busy?()=>act('answer'):null,child:const Text('Submit')),OutlinedButton(onPressed:active&&!busy?()=>act('pass'):null,child:const Text('Pass (−5s)'))]]],
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.orangeAccent)),if(busy&&id==null)const LinearProgressIndicator()
    ])));
  }
}

class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title, required this.body});
  final String title, body;
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Padding(padding: const EdgeInsets.all(24), child: Text(body, style: const TextStyle(fontSize: 20))),
  );
}

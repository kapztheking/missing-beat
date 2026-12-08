import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'profile.dart';
class DailyPage extends StatefulWidget {
 const DailyPage({super.key});
 @override State<DailyPage> createState()=>_DailyPageState();
}
class _DailyPageState extends State<DailyPage>{
 static const base=String.fromEnvironment('GAME_API',defaultValue:'http://10.0.2.2:8080');
 final client=HttpClient()..connectionTimeout=const Duration(seconds:5);
 final answer=TextEditingController(); Map<String,dynamic>? data; bool busy=false; String message='';
 Future<Map<String,dynamic>> call([Map<String,dynamic>? body]) async {final token=await Identity.token();if(token==null)throw Exception('Register in Profile first');final req=await client.openUrl(body==null?'GET':'POST',Uri.parse('$base/daily')).timeout(const Duration(seconds:6));req.headers.set('Authorization','Bearer $token');if(body!=null){req.headers.contentType=ContentType.json;req.write(jsonEncode(body));}final res=await req.close().timeout(const Duration(seconds:6));final result=jsonDecode(await res.transform(utf8.decoder).join().timeout(const Duration(seconds:6))) as Map<String,dynamic>;if(res.statusCode>=400)throw Exception(result['error']);return result;}
 Future<void> load({bool submit=false}) async {if(busy)return;setState(()=>busy=true);try{if(submit){final result=await call({'index':data!['index'],'answer':answer.text});message=result['correct']==true?'Correct!':'Not quite!';answer.clear();}final next=await call();if(mounted)setState(()=>data=next);}catch(e){if(mounted)setState(()=>message=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
 @override void initState(){super.initState();load();}
 @override void dispose(){client.close(force:true);answer.dispose();super.dispose();}
 @override Widget build(BuildContext context){final q=data?['question'];return Scaffold(appBar:AppBar(title:const Text('Daily challenge')),body:ListView(padding:const EdgeInsets.all(24),children:[const Text('Five songs. One challenge every day.',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),if(data!=null)...[Text('${data!['day']} • Score ${data!['score']}/5'),if(q!=null)...[Text('Question ${(data!['index'] as int)+1}/5'),Card(child:Padding(padding:const EdgeInsets.all(24),child:Column(children:[Text(q['clue'],style:const TextStyle(fontSize:28)),Text(q['artist'])]))),TextField(controller:answer,decoration:const InputDecoration(labelText:'Missing word'),onSubmitted:(_)=>load(submit:true)),FilledButton(onPressed:busy?null:()=>load(submit:true),child:const Text('Submit'))]else const Text('Challenge complete! Come back tomorrow.')],Text(message),if(busy)const LinearProgressIndicator(),TextButton(onPressed:busy?null:()=>load(),child:const Text('Refresh'))]));}
}

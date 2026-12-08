import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
class Identity {
 static const storage=FlutterSecureStorage();
 static const base=String.fromEnvironment('GAME_API',defaultValue:'http://10.0.2.2:8080');
 static Future<String?> token()=>storage.read(key:'profile:$base');
 static Future<Map<String,dynamic>> request(String path,{Map<String,dynamic>? body}) async {
 final client=HttpClient()..connectionTimeout=const Duration(seconds:5);
 try {final req=await client.openUrl(body==null?'GET':'POST',Uri.parse('$base$path')).timeout(const Duration(seconds:8));final t=await token();if(t!=null)req.headers.set('Authorization','Bearer $t');if(body!=null){req.headers.contentType=ContentType.json;req.write(jsonEncode(body));}final res=await req.close().timeout(const Duration(seconds:8));final data=jsonDecode(await res.transform(utf8.decoder).join().timeout(const Duration(seconds:8))) as Map<String,dynamic>;if(res.statusCode>=400)throw Exception(data['error']);return data;}finally{client.close(force:true);}
 }
}
class ProfilePage extends StatefulWidget {const ProfilePage({super.key});@override State<ProfilePage> createState()=>_ProfilePageState();}
class _ProfilePageState extends State<ProfilePage>{
 final name=TextEditingController();Map<String,dynamic>? profile;List<dynamic> leaders=[],history=[];bool busy=false,registered=false;String error='';
 @override void initState(){super.initState();load();}
 Future<void> load({bool create=false}) async {if(busy)return;setState((){busy=true;error='';});try{if(create){final d=await Identity.request('/profiles',body:{'name':name.text.trim()});await Identity.storage.write(key:'profile:${Identity.base}',value:d['token'] as String);}final has=await Identity.token()!=null;final me=has?await Identity.request('/me'):null;final board=await Identity.request('/leaderboard');if(mounted)setState((){registered=has;profile=me?['profile'];history=me?['history']??[];leaders=board['players'];});}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> deleteAccount() async {final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete account?'),content:const Text('Your profile, ranking and match history will be removed.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(confirmed!=true||!mounted)return;try{await Identity.request('/account/delete',body:{'confirm':true});await Identity.storage.delete(key:'profile:${Identity.base}');if(mounted)setState((){registered=false;profile=null;history=[];});await load();}catch(e){if(mounted)setState(()=>error=e.toString());}}
 @override void dispose(){name.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Player profile'),actions:[IconButton(onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(20),children:[if(busy)const LinearProgressIndicator(),if(error.isNotEmpty)Text(error),if(!registered)...[const Text('Create your player profile'),TextField(controller:name,maxLength:24,decoration:const InputDecoration(labelText:'Player name')),FilledButton(onPressed:busy?null:()=>load(create:true),child:const Text('Register'))],if(profile!=null)...[Text('${profile!['name']} • ${profile!['division']}',style:const TextStyle(fontSize:26)),Text('${profile!['xp']} XP • ${profile!['wins']} wins • ${profile!['losses']} losses'),Text('Recent matches: ${history.length}'),TextButton(onPressed:busy?null:deleteAccount,child:const Text('Delete account')),for(final m in history.take(5)) Text('Score: ${(m['scores'] as List).join(' – ')}')],const SizedBox(height:24),const Text('Global leaderboard',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),for(var i=0;i<leaders.length;i++) ListTile(leading:Text('${i+1}'),title:Text('${leaders[i]['name']}'),subtitle:Text('${leaders[i]['division']}'),trailing:Text('${leaders[i]['xp']} XP'))]));
}

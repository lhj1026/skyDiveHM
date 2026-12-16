import React from 'react'
import {AppRegistry,Text,View,Pressable,Image} from 'react-native'
import cards from './bitmaps'
function Card() {
  const [flip,set] = React.useState(false)
  const [bitmap,toggle] = React.useState(true)
  return <View style={{flex:1,backgroundColor:'#143E35',justifyContent:'center',alignItems:'center'}}>
    <Text style={{color:'#C4F589',fontSize:18}}>React Native</Text>
    <Pressable onPress={()=>set(!flip)} style={{padding:12}}>
      {bitmap ? <Image source={{uri:cards[Number(flip)]}} style={{width:180,height:72}}/> :
        <Text testID="sky-inner" style={{color:'#FFFFFF',fontSize:52,fontWeight:'bold'}}>{flip?'2638':'7514'}</Text>}
    </Pressable>
    <Text style={{fontSize:14,color:'#FFFFFF'}}>Tap code to change</Text>
    <Pressable testID="rn-mode" onPress={()=>toggle(!bitmap)} style={{padding:18}}>
      <Text style={{fontSize:16,color:'#C4F589'}}>{bitmap?'Switch to Text':'Switch to Image'}</Text>
    </Pressable>
  </View>
}
AppRegistry.registerComponent('SkyCard',()=>Card)

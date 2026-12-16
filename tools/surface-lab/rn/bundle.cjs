const metro = require('metro')
const {getDefaultConfig, mergeConfig} = require('@react-native/metro-config')
const {createHarmonyMetroConfig} = require('@react-native-oh/react-native-harmony/metro.config')
const config = mergeConfig(getDefaultConfig(__dirname),
  createHarmonyMetroConfig({reactNativeHarmonyPackageName:'@react-native-oh/react-native-harmony'}),
  {watchFolders:[__dirname],maxWorkers: 2, resolver:{platforms:['harmony','ios','android']}})
metro.runBuild(config,{entry:'index.js',platform:'harmony',dev:false,minify:true,out:'bundle.harmony.js'})
  .catch(e=>{console.error(e);process.exitCode=1})

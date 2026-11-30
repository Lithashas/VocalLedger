import React from 'react';
import { NavigationContainer } from '@react-navigation/native';
import { createNativeStackNavigator } from '@react-navigation/native-stack';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { View, Text, StyleSheet } from 'react-native';
import ChatScreen from './src/Screens/ChatScreen';
import { COLORS } from './src/Themes';

const Stack = createNativeStackNavigator();

// Temporary placeholder until we build DashboardScreen next
function DashboardPlaceholder() {
  return (
    <View style={styles.placeholder}>
      <Text style={styles.text}>Dashboard coming next</Text>
    </View>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <NavigationContainer>
        <Stack.Navigator initialRouteName="Chat" screenOptions={{ headerShown: false }}>
          <Stack.Screen name="Chat" component={ChatScreen} />
          <Stack.Screen name="Dashboard" component={DashboardPlaceholder} />
        </Stack.Navigator>
      </NavigationContainer>
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  placeholder: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
    backgroundColor: COLORS.background,
  },
  text: {
    fontSize: 18,
    color: COLORS.textPrimary,
  },
});
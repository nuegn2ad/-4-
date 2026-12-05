importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCqWl-tEx0CJZYqrAF7dDQOKNL1NcJt4nU',
  authDomain: 'jinuri-eacff.firebaseapp.com',
  projectId: 'jinuri-eacff',
  storageBucket: 'jinuri-eacff.firebasestorage.app',
  messagingSenderId: '774649333631',
  appId: '1:774649333631:web:2a45e892c0d4aa3dc63c4a'
});

const messaging = firebase.messaging();

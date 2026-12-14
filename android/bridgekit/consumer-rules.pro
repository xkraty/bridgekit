# Applied to apps that use bridgekit, when they shrink with R8.

# push reads the FCM token only when the app has Firebase (it checks with
# Class.forName first); apps without it mustn't fail on the missing class.
-dontwarn com.google.firebase.messaging.**

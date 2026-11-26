# Hanington - Flutter portfolio

A responsive, single-page Flutter portfolio with a Firestore-backed project gallery and Cloudinary-hosted images and videos. Visitors can read project details and view uploaded media. Only a signed-in Firebase user with the `portfolioAdmin: true` custom claim can upload; a Firebase HTTPS function verifies the claim before it signs a Cloudinary upload. Firebase Storage is not used.

## Firebase and Cloudinary setup

1. The `Hanington Portfolio` Firebase project (`hanington-portfolio`) and its Web app (`1:686217275031:web:f63eb0793f3b062df96bd2`) are registered and linked to this directory. Enable **Email/Password** in Authentication, create your administrator account, and create a Firestore database. Deploying Cloud Functions requires a billing-enabled Firebase project.
2. Sign in to Cloudinary with `haningtonmarwa@gmail.com` and create a **signed** upload preset for the portfolio. Restrict its allowed formats to JPG, JPEG, PNG, WebP, GIF, MP4, WebM, and MOV; set the maximum file size to 50 MB; and disable overwriting. Do not make the preset unsigned.
3. Assign the `portfolioAdmin` custom claim to your Firebase Auth UID from a trusted environment. Do not put an Admin SDK service-account key in this website or its source control. For example, with `firebase-admin` installed and Application Default Credentials configured:

   ```js
   import { applicationDefault, initializeApp } from 'firebase-admin/app';
   import { getAuth } from 'firebase-admin/auth';

   initializeApp({ credential: applicationDefault() });
   const auth = getAuth();
   const uid = 'YOUR_ADMIN_USER_UID';
   const user = await auth.getUser(uid);
   await auth.setCustomUserClaims(uid, {
     ...user.customClaims,
     portfolioAdmin: true,
   });
   ```

4. This directory is linked to `hanington-portfolio` in `.firebaserc`. Set the Cloudinary API secret as a Firebase Functions secret:

   ```powershell
   firebase functions:secrets:set CLOUDINARY_API_SECRET
   ```

   Provide the non-secret Cloudinary values to Functions using `functions/.env.<your-project-id>` (this path is gitignored):

   ```dotenv
   CLOUDINARY_CLOUD_NAME=your_cloud_name
   CLOUDINARY_API_KEY=your_api_key
   CLOUDINARY_UPLOAD_PRESET=your_signed_preset_name
   ```

5. Deploy the Firestore rules and signing function:

   ```powershell
   firebase deploy --only firestore:rules,functions
   ```

   Firestore allows public reads, but only the custom-claim administrator can create, edit, or delete project records. The signing function rejects non-admin users; Cloudinary's signed preset enforces file formats, size, and non-overwrite policy. The site does not use Firebase Storage. If a Firebase Storage bucket already exists, deploy the included deny-all rules with `firebase deploy --only storage`; you do not need to create a bucket for this site.

## Build and deploy

Pass the Firebase Web app configuration at build time. Retrieve this app's values with `firebase apps:sdkconfig WEB 1:686217275031:web:f63eb0793f3b062df96bd2 --project hanington-portfolio`. These client configuration values are not service-account secrets. The Functions region defaults to `us-central1`; set `FIREBASE_FUNCTIONS_REGION` if you deploy the function elsewhere.

```powershell
flutter build web --release `
  --dart-define=FIREBASE_API_KEY=YOUR_API_KEY `
  --dart-define=FIREBASE_APP_ID=YOUR_APP_ID `
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=YOUR_SENDER_ID `
  --dart-define=FIREBASE_PROJECT_ID=YOUR_PROJECT_ID `
  --dart-define=FIREBASE_AUTH_DOMAIN=YOUR_PROJECT_ID.firebaseapp.com
firebase deploy --only hosting
```

Without those values, the site still renders, but Firestore projects and administrator sign-in stay disabled. Replace the sample Fiverr URL (`_fiverrUrl`) and display name in `lib/main.dart` with your profile details before launch.

## Local checks

```powershell
flutter pub get
flutter analyze
flutter test
```

# Hanington - Flutter portfolio

A responsive, single-page Flutter portfolio with a Firestore-backed project gallery and Cloudinary-hosted images and videos. Visitors can read project details and view uploaded media. Only a signed-in Firebase user with the `portfolioAdmin: true` custom claim can upload; a Firebase HTTPS function verifies the claim before it signs a Cloudinary upload. Firebase Storage is not used.


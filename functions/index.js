const crypto = require('node:crypto');
const { v2: cloudinary } = require('cloudinary');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { defineSecret, defineString } = require('firebase-functions/params');
const { onRequest } = require('firebase-functions/v2/https');

initializeApp();

const cloudinaryCloudName = defineString('CLOUDINARY_CLOUD_NAME');
const cloudinaryApiKey = defineString('CLOUDINARY_API_KEY');
const cloudinaryUploadPreset = defineString('CLOUDINARY_UPLOAD_PRESET');
const cloudinaryApiSecret = defineSecret('CLOUDINARY_API_SECRET');

exports.signPortfolioUpload = onRequest(
  {
    cors: true,
    secrets: [cloudinaryApiSecret],
  },
  async (request, response) => {
    if (request.method !== 'POST') {
      response.set('Allow', 'POST').status(405).json({ error: 'Method not allowed.' });
      return;
    }

    const authorization = request.get('Authorization') ?? '';
    const match = authorization.match(/^Bearer (.+)$/);
    if (!match) {
      response.status(401).json({ error: 'Authentication is required.' });
      return;
    }

    let decodedToken;
    try {
      decodedToken = await getAuth().verifyIdToken(match[1]);
    } catch (error) {
      response.status(401).json({ error: 'The authentication token is invalid or expired.' });
      return;
    }
    if (decodedToken.portfolioAdmin !== true) {
      response.status(403).json({ error: 'Portfolio administrator access is required.' });
      return;
    }

    const mediaType = request.body?.mediaType;
    if (mediaType !== 'image' && mediaType !== 'video') {
      response.status(400).json({ error: 'Only image and video uploads are supported.' });
      return;
    }

    const timestamp = Math.floor(Date.now() / 1000);
    const folder = 'portfolio-media';
    const publicId = crypto.randomUUID();
    const uploadPreset = cloudinaryUploadPreset.value();
    const signatureParameters = {
      folder,
      overwrite: false,
      public_id: publicId,
      timestamp,
      upload_preset: uploadPreset,
    };

    try {
      const signature = cloudinary.utils.api_sign_request(
        signatureParameters,
        cloudinaryApiSecret.value(),
      );
      response.status(200).json({
        cloudName: cloudinaryCloudName.value(),
        apiKey: cloudinaryApiKey.value(),
        timestamp,
        signature,
        folder,
        publicId,
        uploadPreset,
      });
    } catch (error) {
      console.error('Could not create Cloudinary upload signature.', error);
      response.status(500).json({ error: 'Could not authorize the media upload.' });
    }
  },
);

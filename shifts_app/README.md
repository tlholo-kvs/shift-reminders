# shifts_app

A Flutter app that automates alarms from changing work schedules and supports manually managed alarms.

## In-app voice assistant

The home screen microphone opens a push-to-talk assistant. It can list, create, update, and delete manual alarms. Speech is transcribed by the device speech-recognition service; the transcript and current manual alarms are sent to the .NET API for interpretation. The app shows the proposed operation and requires confirmation before it changes local alarm data or schedules.

The assistant does not edit imported shifts or shift rules. Do not put the Gemini API key in the Flutter app.

### Run the API locally

From the repository root, install the .NET 8 SDK, set `Gemini__ApiKey` in the API process environment, then run:

```powershell
$env:Gemini__ApiKey = "<your Gemini API key>"
cd assistant_api
dotnet run --urls http://0.0.0.0:5080
```

Optionally set `Gemini__Model`; it defaults to `gemini-2.5-flash`.

In a second terminal from the repository root, run the app with the API URL for the target device:

```powershell
cd shifts_app
flutter pub get
flutter run --dart-define=ASSISTANT_API_BASE_URL=http://10.0.2.2:5080
```

`10.0.2.2` reaches the host machine from the Android emulator. For a physical device, use the computer's LAN address. Use HTTPS for iOS devices and for a deployed API.

The API currently has per-IP request throttling but does not implement user authentication. Treat it as a local-development integration until authentication and production abuse controls are added before public deployment. Alarm labels and schedule details are sent to Gemini to resolve commands.

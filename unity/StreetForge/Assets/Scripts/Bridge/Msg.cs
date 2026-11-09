// Berichttypes — moeten exact overeenkomen met lib/unity/unity_message.dart
// en docs/CONTRACT.md.
public static class Msg
{
    // Flutter → Unity
    public const string LoadScene = "loadScene";
    public const string LoadModel = "loadModel";
    public const string ApplyColor = "applyColor";
    public const string ApplyPart = "applyPart";
    public const string ApplyPartColor = "applyPartColor";
    public const string LoadConfiguration = "loadConfiguration";
    public const string StartRace = "startRace";
    public const string Steer = "steer";
    public const string SetCameraMode = "setCameraMode";

    // Unity → Flutter
    public const string SceneReady = "sceneReady";
    public const string TargetFound = "targetFound";
    public const string TargetLost = "targetLost";
    public const string PartTapped = "partTapped";
    public const string ConfigurationState = "configurationState";
    public const string LapCompleted = "lapCompleted";
    public const string RaceFinished = "raceFinished";
    public const string LiveReady = "liveReady";
    public const string SetDiorama = "setDiorama";
    public const string CarLoaded = "carLoaded";
    public const string LoadGhost = "loadGhost";
    public const string GhostRecorded = "ghostRecorded";
    public const string RaceCountdown = "raceCountdown";
    public const string RaceTelemetry = "raceTelemetry";
    // PvP
    public const string LoadOpponent = "loadOpponent";        // Flutter → Unity
    public const string OpponentSamples = "opponentSamples";  // Flutter → Unity
    public const string ClearOpponents = "clearOpponents";    // Flutter → Unity
    public const string PvpSamples = "pvpSamples";            // Unity → Flutter
}

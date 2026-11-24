/// <summary>
/// Het actieve thema: een seizoen (kerst, halloween, pasen), een vast thema (toon, woestijn) of geen. Flutter beslist welk thema
/// actief is (datum of instelling) en stuurt setTheme {theme, carDeco}; FlutterBridge zet het hier.
/// Blijft bewaard over scènewissels heen; scripts lezen Current en luisteren naar Changed.
/// </summary>
public static class Season
{
    public const string None = "none", Christmas = "christmas", Halloween = "halloween", Easter = "easter";
    // vaste thema's (niet aan een datum gebonden)
    public const string Toon = "toon", Desert = "desert";
    // "cars": andere automodellen (skins, zie AssetCatalog.skins) in een woestijnwereld
    public const string Cars = "cars";

    public static string Current { get; private set; } = None;
    /// <summary>Versiering op de auto zelf (rendiergewei, heksenhoed, konijnenoren).</summary>
    public static bool CarDeco { get; private set; } = true;
    public static bool Active => Current != None;

    public static event System.Action Changed;

    public static void Set(string theme, bool carDeco)
    {
        theme = theme switch { Christmas or Halloween or Easter or Toon or Desert or Cars => theme, _ => None };
        if (theme == Current && carDeco == CarDeco) return;
        Current = theme;
        CarDeco = carDeco;
        Changed?.Invoke();
    }
}

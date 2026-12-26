using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using PKHeX.Core;

namespace MgdbExporter;

public sealed class ExportedEventRecord
{
    [JsonPropertyName("event_id")] public required string EventId { get; init; }
    [JsonPropertyName("pokemon_id")] public required int PokemonId { get; init; }
    [JsonPropertyName("form")] public required string Form { get; init; }
    [JsonPropertyName("generation")] public required int Generation { get; init; }
    [JsonPropertyName("game_versions")] public required string GameVersions { get; init; }
    [JsonPropertyName("category")] public required string Category { get; init; }
    [JsonPropertyName("region_code")] public required string RegionCode { get; init; }
    [JsonPropertyName("distribution_type")] public required string DistributionType { get; init; }
    [JsonPropertyName("title_en")] public required string TitleEn { get; init; }
    [JsonPropertyName("title_de")] public required string TitleDe { get; init; }
    [JsonPropertyName("ot_name")] public string OtName { get; init; } = "";
    [JsonPropertyName("trainer_id")] public string TrainerId { get; init; } = "";
    [JsonPropertyName("secret_id")] public string SecretId { get; init; } = "";
    [JsonPropertyName("level")] public int Level { get; init; }
    [JsonPropertyName("pokeball")] public string Pokeball { get; init; } = "";
    [JsonPropertyName("ribbons_json")] public string RibbonsJson { get; init; } = "[]";
    [JsonPropertyName("moves_json")] public string MovesJson { get; init; } = "{}";
    [JsonPropertyName("ability")] public string Ability { get; init; } = "";
    [JsonPropertyName("nature")] public string Nature { get; init; } = "";
    [JsonPropertyName("ivs_json")] public string IvsJson { get; init; } = "{}";
    [JsonPropertyName("evs_json")] public string EvsJson { get; init; } = "{}";
    [JsonPropertyName("held_item")] public string HeldItem { get; init; } = "";
    [JsonPropertyName("tera_type")] public string TeraType { get; init; } = "";
    [JsonPropertyName("gender")] public string Gender { get; init; } = "";
    [JsonPropertyName("shiny_type")] public string ShinyType { get; init; } = "shiny_locked";
    [JsonPropertyName("language_lock")] public string LanguageLock { get; init; } = "ANY_GAME_LANG";
    [JsonPropertyName("events_gallery_path")] public string EventsGalleryPath { get; init; } = "";
}

public static class Program
{
    private static readonly HashSet<string> SupportedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".wc9", ".wc8", ".wc7", ".wc6", ".wc5", ".pgf", ".wc4", ".pcd", ".pgt", ".wc3",
        ".pk3", ".pk4", ".pk5", ".pk6", ".pk7", ".pk8", ".pk9", ".pb7", ".pa8", ".pb8",
        ".wa8", ".wb8", ".wc7full", ".wc6full", ".wc8full", ".wc9full"
    };

    private static readonly string[] StatNames = ["hp", "atk", "def", "spa", "spd", "spe"];

    public static int Main(string[] args)
    {
        string? inputDir = null;
        string? outputFile = null;

        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "--input" && i + 1 < args.Length)
                inputDir = args[++i];
            else if (args[i] == "--output" && i + 1 < args.Length)
                outputFile = args[++i];
        }

        if (string.IsNullOrWhiteSpace(inputDir) || string.IsNullOrWhiteSpace(outputFile))
        {
            Console.Error.WriteLine("Usage: mgdb_exporter --input <events_gallery_dir> --output <events_mgdb.json>");
            return 2;
        }

        if (!Directory.Exists(inputDir))
        {
            Console.Error.WriteLine($"Input directory not found: {inputDir}");
            return 1;
        }

        var records = new List<ExportedEventRecord>();
        var files = Directory.EnumerateFiles(inputDir, "*.*", SearchOption.AllDirectories)
            .Where(f => SupportedExtensions.Contains(Path.GetExtension(f)))
            .OrderBy(f => f, StringComparer.OrdinalIgnoreCase)
            .ToList();

        int skipped = 0;
        foreach (var file in files)
        {
            var relPath = Path.GetRelativePath(inputDir, file).Replace('\\', '/');
            // Exclude Pokemon GO distributions
            if (IsPokemonGoPath(relPath))
            {
                skipped++;
                continue;
            }

            try
            {
                var record = ParseFile(file, relPath);
                if (record != null && record.PokemonId > 0)
                {
                    records.Add(record);
                }
                else
                {
                    skipped++;
                }
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"[warn] Skipping {relPath}: {ex.Message}");
                skipped++;
            }
        }

        records = records
            .OrderBy(r => r.Generation)
            .ThenBy(r => r.PokemonId)
            .ThenBy(r => r.EventId, StringComparer.Ordinal)
            .ToList();

        var outParent = Path.GetDirectoryName(Path.GetFullPath(outputFile));
        if (!string.IsNullOrEmpty(outParent))
            Directory.CreateDirectory(outParent);

        var options = new JsonSerializerOptions
        {
            WriteIndented = true,
            Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
        };
        File.WriteAllText(outputFile, JsonSerializer.Serialize(records, options), new UTF8Encoding(false));
        Console.WriteLine($"Exported {records.Count} event records (skipped {skipped}) to {outputFile}");
        return 0;
    }

    private static bool IsPokemonGoPath(string relPath)
    {
        var lower = relPath.ToLowerInvariant();
        return lower.Contains("/go/") || lower.Contains("pokemon go") || lower.Contains("pokémon go");
    }

    private static ExportedEventRecord? ParseFile(string fullPath, string relPath)
    {
        var bytes = File.ReadAllBytes(fullPath);
        var ext = Path.GetExtension(fullPath);

        // Try MysteryGift first
        var mg = MysteryGift.GetMysteryGift(bytes, ext);
        if (mg != null && mg.IsEntity && mg.Species > 0)
        {
            return FromMysteryGift(mg, relPath);
        }

        // Fallback: try raw PKM entity (.pk3..pk9, .pb7, .pa8, .pb8)
        var pk = EntityFormat.GetFromBytes(bytes);
        if (pk != null && pk.Species > 0)
        {
            return FromEntity(pk, relPath);
        }

        return null;
    }

    private static ExportedEventRecord FromMysteryGift(MysteryGift mg, string relPath)
    {
        int gen = InferGenerationFromPathOrGift(relPath, mg.Generation);
        string region = InferRegionFromPath(relPath);
        string category = InferCategoryFromPath(relPath, gen);
        string distType = InferDistributionType(relPath, category);
        string cardTitle = CleanString(mg.CardTitle);
        string fallbackTitle = string.IsNullOrEmpty(cardTitle)
            ? Path.GetFileNameWithoutExtension(relPath)
            : cardTitle;

        string eventId = BuildEventId(gen, mg.CardID, mg.Species, relPath);
        string shinyType = MapShinyType(mg.Shiny);
        string langLock = InferLanguageLock(relPath, gen);
        string ball = mg.Ball > 0 ? ((Ball)mg.Ball).ToString().ToLowerInvariant() : "cherish";
        string gender = mg.Gender switch { 0 => "M", 1 => "F", 2 => "N", _ => "random" };

        var moves = new[] { mg.Moves.Move1, mg.Moves.Move2, mg.Moves.Move3, mg.Moves.Move4 }
            .Where(m => m > 0)
            .Select(m => m.ToString())
            .ToList();
        var relearn = new List<string>();
        if (mg is IRelearn r)
        {
            relearn.AddRange(
                new[] { r.Relearn.Move1, r.Relearn.Move2, r.Relearn.Move3, r.Relearn.Move4 }
                    .Where(m => m > 0)
                    .Select(m => m.ToString())
            );
        }
        var movesJson = JsonSerializer.Serialize(new { moves, relearn_moves = relearn });

        var ribbons = new List<string>();
        if (mg is IRibbonSetEvent3 r3) AddEventRibbons3(r3, ribbons);
        if (mg is IRibbonSetEvent4 r4) AddEventRibbons4(r4, ribbons);

        string nature = mg switch
        {
            WC9 wc9 when wc9.Nature != Nature.Random => wc9.Nature.ToString(),
            WC8 wc8 when wc8.Nature != Nature.Random => wc8.Nature.ToString(),
            WC7 wc7 when wc7.Nature != Nature.Random => wc7.Nature.ToString(),
            WC6 wc6 when wc6.Nature != Nature.Random => wc6.Nature.ToString(),
            PGF pgf when pgf.Nature != Nature.Random => pgf.Nature.ToString(),
            _ => "random"
        };
        string heldItem = mg.HeldItem > 0 ? mg.HeldItem.ToString() : "";
        string ability = mg.AbilityType switch
        {
            0 => "ability_1",
            1 => "ability_2",
            2 => "hidden",
            3 => "random_12",
            4 => "random_12h",
            _ => ""
        };

        string ot = CleanString(mg.OriginalTrainerName);
        string tid = mg.TID16.ToString("D5");
        string sid = mg.SID16.ToString("D5");

        return new ExportedEventRecord
        {
            EventId = eventId,
            PokemonId = mg.Species,
            Form = mg.Form > 0 ? mg.Form.ToString() : "normal",
            Generation = gen,
            GameVersions = InferGamesFromPath(relPath, gen),
            Category = category,
            RegionCode = region,
            DistributionType = distType,
            TitleEn = fallbackTitle,
            TitleDe = fallbackTitle,
            OtName = ot,
            TrainerId = tid,
            SecretId = sid,
            Level = mg.Level,
            Pokeball = ball,
            RibbonsJson = JsonSerializer.Serialize(ribbons),
            MovesJson = movesJson,
            Ability = ability,
            Nature = nature,
            IvsJson = "{}",
            EvsJson = "{}",
            HeldItem = heldItem,
            TeraType = "",
            Gender = gender,
            ShinyType = shinyType,
            LanguageLock = langLock,
            EventsGalleryPath = relPath
        };
    }

    private static ExportedEventRecord FromEntity(PKM pk, string relPath)
    {
        int gen = InferGenerationFromPathOrGift(relPath, pk.Generation);
        string region = InferRegionFromPath(relPath);
        string category = InferCategoryFromPath(relPath, gen);
        string distType = InferDistributionType(relPath, category);
        string title = Path.GetFileNameWithoutExtension(relPath);
        string eventId = BuildEventId(gen, 0, pk.Species, relPath);

        var moves = new[] { pk.Move1, pk.Move2, pk.Move3, pk.Move4 }
            .Where(m => m > 0)
            .Select(m => m.ToString())
            .ToList();
        var relearn = new[] { pk.RelearnMove1, pk.RelearnMove2, pk.RelearnMove3, pk.RelearnMove4 }
            .Where(m => m > 0)
            .Select(m => m.ToString())
            .ToList();

        var ivs = new Dictionary<string, int>
        {
            [StatNames[0]] = pk.IV_HP,
            [StatNames[1]] = pk.IV_ATK,
            [StatNames[2]] = pk.IV_DEF,
            [StatNames[3]] = pk.IV_SPA,
            [StatNames[4]] = pk.IV_SPD,
            [StatNames[5]] = pk.IV_SPE
        };
        var evs = new Dictionary<string, int>
        {
            [StatNames[0]] = pk.EV_HP,
            [StatNames[1]] = pk.EV_ATK,
            [StatNames[2]] = pk.EV_DEF,
            [StatNames[3]] = pk.EV_SPA,
            [StatNames[4]] = pk.EV_SPD,
            [StatNames[5]] = pk.EV_SPE
        };

        string gender = pk.Gender switch { 0 => "M", 1 => "F", 2 => "N", _ => "random" };
        string shinyType = pk.IsShiny ? "guaranteed_shiny" : "shiny_possible";

        return new ExportedEventRecord
        {
            EventId = eventId,
            PokemonId = pk.Species,
            Form = pk.Form > 0 ? pk.Form.ToString() : "normal",
            Generation = gen,
            GameVersions = InferGamesFromPath(relPath, gen),
            Category = category,
            RegionCode = region,
            DistributionType = distType,
            TitleEn = title,
            TitleDe = title,
            OtName = CleanString(pk.OriginalTrainerName),
            TrainerId = pk.TID16.ToString("D5"),
            SecretId = pk.SID16.ToString("D5"),
            Level = pk.MetLevel > 0 ? pk.MetLevel : pk.CurrentLevel,
            Pokeball = pk.Ball > 0 ? ((Ball)pk.Ball).ToString().ToLowerInvariant() : "poke",
            RibbonsJson = "[]",
            MovesJson = JsonSerializer.Serialize(new { moves, relearn_moves = relearn }),
            Ability = pk.Ability.ToString(),
            Nature = pk.Nature.ToString(),
            IvsJson = JsonSerializer.Serialize(ivs),
            EvsJson = JsonSerializer.Serialize(evs),
            HeldItem = pk.HeldItem > 0 ? pk.HeldItem.ToString() : "",
            TeraType = pk is ITeraType tera ? tera.TeraTypeOriginal.ToString() : "",
            Gender = gender,
            ShinyType = shinyType,
            LanguageLock = InferLanguageLock(relPath, gen),
            EventsGalleryPath = relPath
        };
    }

    private static void AddEventRibbons3(IRibbonSetEvent3 r, List<string> target)
    {
        if (r.RibbonEarth) target.Add("earth");
        if (r.RibbonNational) target.Add("national");
        if (r.RibbonCountry) target.Add("country");
        if (r.RibbonChampionBattle) target.Add("battle_champion");
        if (r.RibbonChampionRegional) target.Add("regional_champion");
        if (r.RibbonChampionNational) target.Add("national_champion");
    }

    private static void AddEventRibbons4(IRibbonSetEvent4 r, List<string> target)
    {
        if (r.RibbonClassic) target.Add("classic");
        if (r.RibbonWishing) target.Add("wishing");
        if (r.RibbonPremier) target.Add("premier");
        if (r.RibbonEvent) target.Add("event");
        if (r.RibbonBirthday) target.Add("birthday");
        if (r.RibbonSpecial) target.Add("special");
        if (r.RibbonWorld) target.Add("world");
        if (r.RibbonChampionWorld) target.Add("world_champion");
        if (r.RibbonSouvenir) target.Add("souvenir");
    }

    private static string MapShinyType(Shiny shiny) => shiny switch
    {
        Shiny.Always or Shiny.AlwaysStar or Shiny.AlwaysSquare => "guaranteed_shiny",
        Shiny.Never => "shiny_locked",
        _ => "shiny_possible"
    };

    private static int InferGenerationFromPathOrGift(string relPath, byte fallbackGen)
    {
        for (int g = 9; g >= 1; g--)
        {
            if (relPath.Contains($"Gen {g}", StringComparison.OrdinalIgnoreCase) ||
                relPath.Contains($"Generation {g}", StringComparison.OrdinalIgnoreCase) ||
                relPath.EndsWith($".wc{g}", StringComparison.OrdinalIgnoreCase) ||
                relPath.EndsWith($".pk{g}", StringComparison.OrdinalIgnoreCase))
            {
                return g;
            }
        }
        return fallbackGen > 0 ? fallbackGen : 9;
    }

    private static string InferCategoryFromPath(string relPath, int gen)
    {
        var lower = relPath.ToLowerInvariant();
        if (lower.Contains("home")) return "HOME";
        if (lower.Contains("ranger") || lower.Contains("channel") || lower.Contains("colosseum") ||
            lower.Contains("ranch") || lower.Contains("dream world") || lower.Contains("bank") ||
            lower.Contains("bonus disc"))
        {
            return "SPINOFF";
        }
        return $"MAIN_GEN{Math.Clamp(gen, 1, 9)}";
    }

    private static string InferRegionFromPath(string relPath)
    {
        var upper = relPath.ToUpperInvariant();
        if (upper.Contains("WORLDS") || upper.Contains("POKEMON CENTER") || upper.Contains("PC ") || upper.Contains("IN-LIFE"))
            return "IN_LIFE";
        if (upper.Contains("JPN") || upper.Contains("(JP)")) return "JP";
        if (upper.Contains("KOR") || upper.Contains("(KR)")) return "KR";
        if (upper.Contains("CHT") || upper.Contains("CHS") || upper.Contains("TW") || upper.Contains("HK")) return "TW_HK";
        if (upper.Contains("USA") || upper.Contains("(NA)")) return "NA";
        if (upper.Contains("EUR") || upper.Contains("PAL") || upper.Contains("GER") || upper.Contains("FRE") || upper.Contains("ITA") || upper.Contains("SPA"))
            return "EU";
        return "GLOBAL";
    }

    private static string InferDistributionType(string relPath, string category)
    {
        if (category == "HOME") return "HOME_GIFT";
        if (category == "SPINOFF") return "SPINOFF_TRANSFER";
        var lower = relPath.ToLowerInvariant();
        if (lower.Contains("qr")) return "QR_CODE";
        if (lower.Contains("serial") || lower.Contains("code")) return "SERIAL_CODE";
        if (lower.Contains("local") || lower.Contains("in-life") || lower.Contains("worlds") || lower.Contains("pokemon center"))
            return "LOCAL_IN_LIFE";
        return "WIFI";
    }

    private static string InferLanguageLock(string relPath, int gen)
    {
        var upper = relPath.ToUpperInvariant();
        foreach (var lang in new[] { "GER", "ENG", "JPN", "KOR", "FRE", "ITA", "SPA", "CHS", "CHT" })
        {
            if (upper.Contains($"({lang})") || upper.Contains($" {lang} ") || upper.Contains($"_{lang}_"))
                return $"FIXED:{lang}";
        }
        return gen <= 5 ? "CONSOLE_REGION" : "ANY_GAME_LANG";
    }

    private static string InferGamesFromPath(string relPath, int gen)
    {
        var lower = relPath.ToLowerInvariant();
        var ext = Path.GetExtension(lower);

        if (lower.Contains("/home/") || lower.Contains("pokémon home") || lower.Contains("pokemon home"))
            return "home";

        // File-extension precision first (Switch / 3DS / NDS)
        if (ext == ".wa8" || ext == ".pa8") return "la";
        if (ext == ".wb8" || ext == ".pb8") return "bdsp";
        if (ext == ".pb7") return "lgpe";

        var matched = new List<string>();
        void Add(string tok) { if (!matched.Contains(tok)) matched.Add(tok); }

        if (gen == 9)
        {
            if (lower.Contains("z-a") || lower.Contains("plza") || lower.Contains("za/")) Add("za");
            if (lower.Contains("scarlet") || lower.Contains("violet") || lower.Contains("/sv/") || ext is ".wc9" or ".pk9") Add("sv");
        }
        else if (gen == 8)
        {
            if (lower.Contains("arceus") || lower.Contains("hisui") || lower.Contains("pla")) Add("la");
            if (lower.Contains("brilliant") || lower.Contains("shining") || lower.Contains("bdsp")) Add("bdsp");
            if (lower.Contains("sword") || lower.Contains("shield") || lower.Contains("swsh")) Add("swsh");
        }
        else if (gen == 7)
        {
            if (lower.Contains("let's go") || lower.Contains("lets go") || lower.Contains("lgpe")) Add("lgpe");
            if (lower.Contains("ultra") || lower.Contains("usum")) Add("usum");
            if (lower.Contains("sun & moon") || lower.Contains("sun and moon") || lower.Contains("/sm/") || lower.Contains(" sm ")) Add("sm");
        }
        else if (gen == 6)
        {
            if (lower.Contains("omega") || lower.Contains("alpha") || lower.Contains("oras")) Add("oras");
            if (lower.Contains("x & y") || lower.Contains("x and y") || lower.Contains("/xy/") || lower.Contains(" xy ")) Add("xy");
        }
        else if (gen == 5)
        {
            if (lower.Contains("b2w2") || lower.Contains("black 2") || lower.Contains("white 2") || lower.Contains("bw2")) Add("b2w2");
            if (lower.Contains("/bw/") || lower.Contains("black & white") || lower.Contains("black and white")) Add("bw");
        }
        else if (gen == 4)
        {
            if (lower.Contains("hgss") || lower.Contains("heartgold") || lower.Contains("soulsilver") || lower.Contains("hg & ss")) Add("hgss");
            if (lower.Contains("platinum") || lower.Contains("/pt/") || lower.Contains(" pt ")) Add("pt");
            if (lower.Contains("diamond") || lower.Contains("pearl") || lower.Contains("/dp/") || lower.Contains("d/p")) Add("dp");
        }
        else if (gen == 3)
        {
            if (lower.Contains("frlg") || lower.Contains("firered") || lower.Contains("leafgreen")) Add("frlg");
            if (lower.Contains("rse") || lower.Contains("ruby") || lower.Contains("sapphire") || lower.Contains("emerald")) Add("rse");
        }

        if (matched.Count > 0) return string.Join(",", matched);

        return gen switch
        {
            9 => "sv",
            8 => "swsh,bdsp,la",
            7 => "sm,usum,lgpe",
            6 => "xy,oras",
            5 => "bw,b2w2",
            4 => "dp,pt,hgss",
            3 => "rse,frlg",
            2 => "gsc",
            1 => "rby",
            _ => ""
        };
    }

    private static string BuildEventId(int gen, int cardId, ushort species, string relPath)
    {
        var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(relPath)))[..8].ToLowerInvariant();
        return cardId > 0
            ? $"g{gen}_c{cardId}_{species}_{hash}"
            : $"g{gen}_p{species}_{hash}";
    }

    private static string CleanString(string? s) =>
        string.IsNullOrWhiteSpace(s) ? "" : s.Trim().Replace("\0", "");
}

// LicenseCheckNet - ground-truth .NET sample for the ILSpy stage.
using System;
using System.Globalization;
using System.IO;

namespace LicenseCheckNet
{
    public enum Tier { None = 0, Basic = 1, Pro = 2, Enterprise = 3 }

    public static class LicenseValidator
    {
        private const uint SecretSalt = 0x5A17;

        public static uint ComputeChecksum(uint a, uint b, uint c)
        {
            return ((a * 31u + b * 17u + c * 7u) ^ SecretSalt) & 0xFFFFu;
        }

        public static bool Validate(string key, out Tier tier)
        {
            tier = Tier.None;
            if (key == null || key.Length != 19) return false;
            string[] parts = key.Split('-');
            if (parts.Length != 4) return false;
            uint[] v = new uint[4];
            for (int i = 0; i < 4; i++)
                if (!uint.TryParse(parts[i], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out v[i])) return false;
            if (ComputeChecksum(v[0], v[1], v[2]) != v[3]) return false;
            int t = (int)((v[0] >> 12) & 0xF);
            if (t < 1 || t > 3) return false;
            tier = (Tier)t;
            return true;
        }
    }

    public static class Pricing
    {
        public static decimal ApplyDiscount(decimal price, Tier tier, int seats)
        {
            int pct = tier switch { Tier.Pro => 15, Tier.Enterprise => 30, _ => 0 };
            if (seats >= 50) pct += 5;
            pct = Math.Min(pct, 32);
            return price - price * pct / 100m;
        }
    }

    internal class Program
    {
        private static int Main(string[] args)
        {
            string key = args.Length > 0 ? args[0] : "2ABC-1234-0F0F-91B6";
            int seats = args.Length > 1 ? int.Parse(args[1]) : 10;
            if (!LicenseValidator.Validate(key, out Tier tier))
            {
                Console.WriteLine("Invalid license key: " + key);
                return 1;
            }
            Console.WriteLine($"License OK, tier={tier}");
            Console.WriteLine($"Price for {seats} seats: {Pricing.ApplyDiscount(99m * seats, tier, seats)}");
            string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LicenseCheckNet");
            Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(dir, "config.ini"), $"[license]\nkey={key}\ntier={(int)tier}\n");
            return 0;
        }
    }
}

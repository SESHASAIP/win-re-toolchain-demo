using System;
using System.IO;

namespace LicenseCheckNet;

internal class Program
{
	private static int Main(string[] args)
	{
		string text = ((args.Length != 0) ? args[0] : "2ABC-1234-0F0F-91B6");
		int num = ((args.Length > 1) ? int.Parse(args[1]) : 10);
		if (!LicenseValidator.Validate(text, out var tier))
		{
			Console.WriteLine("Invalid license key: " + text);
			return 1;
		}
		Console.WriteLine($"License OK, tier={tier}");
		Console.WriteLine($"Price for {num} seats: {Pricing.ApplyDiscount(99m * (decimal)num, tier, num)}");
		string text2 = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LicenseCheckNet");
		Directory.CreateDirectory(text2);
		File.WriteAllText(Path.Combine(text2, "config.ini"), $"[license]\nkey={text}\ntier={(int)tier}\n");
		return 0;
	}
}

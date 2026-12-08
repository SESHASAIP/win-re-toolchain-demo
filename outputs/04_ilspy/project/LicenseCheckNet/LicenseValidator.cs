using System.Globalization;

namespace LicenseCheckNet;

public static class LicenseValidator
{
	private const uint SecretSalt = 23063u;

	public static uint ComputeChecksum(uint a, uint b, uint c)
	{
		return ((a * 31 + b * 17 + c * 7) ^ 0x5A17) & 0xFFFF;
	}

	public static bool Validate(string key, out Tier tier)
	{
		tier = Tier.None;
		if (key == null || key.Length != 19)
		{
			return false;
		}
		string[] array = key.Split('-');
		if (array.Length != 4)
		{
			return false;
		}
		uint[] array2 = new uint[4];
		for (int i = 0; i < 4; i++)
		{
			if (!uint.TryParse(array[i], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out array2[i]))
			{
				return false;
			}
		}
		if (ComputeChecksum(array2[0], array2[1], array2[2]) != array2[3])
		{
			return false;
		}
		int num = (int)((array2[0] >> 12) & 0xF);
		if (num < 1 || num > 3)
		{
			return false;
		}
		tier = (Tier)num;
		return true;
	}
}

using System;

namespace LicenseCheckNet;

public static class Pricing
{
	public static decimal ApplyDiscount(decimal price, Tier tier, int seats)
	{
		int num = tier switch
		{
			Tier.Pro => 15, 
			Tier.Enterprise => 30, 
			_ => 0, 
		};
		if (seats >= 50)
		{
			num += 5;
		}
		num = Math.Min(num, 32);
		return price - price * (decimal)num / 100m;
	}
}

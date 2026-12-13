using System.Text;
using System.Text.Json;
using OidcDemo.Configuration;
using Xunit;

namespace OidcDemo.Tests.Configuration;

public class AccessTokenCheckTests
{
    [Fact]
    public void RejectsEmptyMalformedOrDuplicateRequirements()
    {
        string?[] invalid =
        [
            null, "", "  ", "x,", ",x", "a,,b", "x=", "=v", "x=v=w", "x==v", "x!=v",
            "!x", "x>=v", "x=<v", "x=\"v\"", "x='v'", "(x)", "x=v|w", "x=v||w", "x=v&&w",
            "x=v*", "x=v?", "x=a\\b", "x=v\n", "\tx", "x=\u0085v", "x.y=v", "9x", "-x",
            "x, x", "x=v, x = v", "x=v,x=w,x=v"
        ];
        foreach (var setting in invalid)
            Assert.Throws<InvalidOperationException>(() => new AccessTokenCheck(setting));
    }

    [Theory]
    [InlineData(" _kind-v2 = https://demo.invalid/p:2#resource ", """{"_kind-v2":"https://demo.invalid/p:2#resource"}""", true)]
    [InlineData("aud=api", """{"aud":"api"}""", true)]
    [InlineData("aud=api", """{"aud":["spa","api","userinfo"]}""", true)]
    [InlineData("aud=api", """{"Aud":"api"}""", false)]
    [InlineData("aud=api", """{"aud":"API"}""", false)]
    [InlineData("aud=api", """{"aud":" api "}""", false)]
    [InlineData("aud=api", """{"aud":"other-api"}""", false)]
    [InlineData("marker=$CLIENT_ID", """{"marker":"$CLIENT_ID"}""", true)]
    [InlineData("marker=$CLIENT_ID", """{"marker":"spa"}""", false)]
    [InlineData("other=api", """{"other":["api","extra"]}""", true)]
    [InlineData("other", """{"other":["api","extra"]}""", false)]
    [InlineData("other", "{}", false)]
    [InlineData("aud=api", "[]", false)]
    [InlineData("uid,scope", """{"uid":["id"],"scope":"arbitrary"}""", false)]
    [InlineData("uid,scope", """{"uid":"id","scope":["arbitrary"]}""", false)]
    [InlineData("azp,azp=spa,uid,scope", """{"azp":["spa"],"uid":"id","scope":"arbitrary"}""", false)]
    [InlineData("azp,azp=spa,uid,scope", """{"azp":"spa","uid":"id","scope":"arbitrary"}""", true)]
    public void ChecksExactClaimValues(string setting, string claims, bool expected) =>
        Assert.Equal(expected, Matches(setting, claims));

    [Theory]
    [InlineData("null")]
    [InlineData("false")]
    [InlineData("1")]
    [InlineData("{}")]
    [InlineData("[]")]
    [InlineData("\"\"")]
    [InlineData("\" \"")]
    [InlineData("\"\u00a0\"")]
    [InlineData("""["api",null]""")]
    [InlineData("""["api",true]""")]
    [InlineData("""["api",1]""")]
    [InlineData("""["api",""]""")]
    [InlineData("""["api","  "]""")]
    [InlineData("""["api",{}]""")]
    [InlineData("""["api",["api"]]""")]
    public void RejectsMixedInvalidAndBlankClaimShapes(string value)
    {
        var claims = $$"""{"other":{{value}}}""";
        Assert.False(Matches("other=api", claims));
        Assert.False(Matches("other", claims));
    }

    [Theory]
    [InlineData("""{"aud":["userinfo","api"],"roles":["admin","customer"],"uid":"user","scope":"arbitrary"}""", true)]
    [InlineData("""{"aud":["api","userinfo"],"roles":["customer","admin"],"uid":"user","scope":"arbitrary"}""", true)]
    [InlineData("""{"aud":["userinfo","api"],"roles":["admin"],"uid":"user","scope":"arbitrary"}""", false)]
    [InlineData("""{"aud":"api","roles":["admin","customer"],"uid":"user","scope":"arbitrary"}""", false)]
    [InlineData("""{"aud":["userinfo","api"],"roles":"admin","uid":"user","scope":"arbitrary"}""", false)]
    public void CombinesAllRequirements(string claims, bool expected) =>
        Assert.Equal(expected, Matches("aud=api,aud=userinfo,roles=customer,roles=admin,uid,scope", claims));

    [Theory]
    [InlineData("""{"aud":"api","aud":"api"}""")]
    [InlineData("""{"aud":"api","extra":{"a":1,"a":2}}""")]
    [InlineData("""{"aud":"api"}{}""")]
    public void RejectsAmbiguousOrInvalidJson(string claims) =>
        Assert.ThrowsAny<JsonException>(() => AccessTokenCheck.ReadClaims(Encoding.UTF8.GetBytes(claims)));

    private static bool Matches(string setting, string claims)
    {
        using var document = AccessTokenCheck.ReadClaims(Encoding.UTF8.GetBytes(claims));
        return new AccessTokenCheck(setting).Matches(document.RootElement);
    }
}

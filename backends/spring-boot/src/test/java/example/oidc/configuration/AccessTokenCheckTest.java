package example.oidc.configuration;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatIllegalArgumentException;

import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

class AccessTokenCheckTest {
  private final JsonMapper mapper = JsonMapper.builder().build();

  @Test
  void rejectsEmptyMalformedOrDuplicateRequirements() {
    String[] invalid = {
      null,
      "",
      "  ",
      "x,",
      ",x",
      "a,,b",
      "x=",
      "=v",
      "x=v=w",
      "x==v",
      "x!=v",
      "!x",
      "x>=v",
      "x=<v",
      "x=\"v\"",
      "x='v'",
      "(x)",
      "x=v|w",
      "x=v||w",
      "x=v&&w",
      "x=v*",
      "x=v?",
      "x=a\\b",
      "x=v\n",
      "\tx",
      "x=\u0085v",
      "x.y=v",
      "9x",
      "-x",
      "x, x",
      "x=v, x = v",
      "x=v,x=w,x=v",
    };
    for (String setting : invalid) {
      assertThatIllegalArgumentException()
          .as("setting %s", setting)
          .isThrownBy(() -> new AccessTokenCheck(setting, mapper));
    }
  }

  @Test
  void checksCaseSensitiveLiteralStringsAndFullArrayMembership() {
    assertMatch(
        " _kind-v2 = https://demo.invalid/p:2#resource ",
        """
        {"_kind-v2":"https://demo.invalid/p:2#resource"}
        """,
        true);
    assertMatch("aud=api", "{\"aud\":\"api\"}", true);
    assertMatch("aud=api", "{\"aud\":[\"spa\",\"api\",\"userinfo\"]}", true);
    assertMatch("aud=api", "{\"Aud\":\"api\"}", false);
    assertMatch("aud=api", "{\"aud\":\"API\"}", false);
    assertMatch("aud=api", "{\"aud\":\" api \"}", false);
    assertMatch("aud=api", "{\"aud\":\"other-api\"}", false);
    assertMatch("marker=$CLIENT_ID", "{\"marker\":\"$CLIENT_ID\"}", true);
    assertMatch("marker=$CLIENT_ID", "{\"marker\":\"spa\"}", false);

    String[] invalid = {
      "null",
      "false",
      "1",
      "{}",
      "[]",
      "\"\"",
      "\" \"",
      "\"\u00a0\"",
      "[\"api\",null]",
      "[\"api\",true]",
      "[\"api\",1]",
      "[\"api\",\"\"]",
      "[\"api\",\"  \"]",
      "[\"api\",{}]",
      "[\"api\",[\"api\"]]",
    };
    for (String value : invalid) {
      assertMatch("other=api", "{\"other\":" + value + "}", false);
      assertMatch("other", "{\"other\":" + value + "}", false);
    }
    assertMatch("other=api", "{\"other\":[\"api\",\"extra\"]}", true);
    assertMatch("other", "{\"other\":[\"api\",\"extra\"]}", false);
    assertMatch("other", "{}", false);
  }

  @Test
  void combinesAllRequirementsAndNeverChoosesBetweenDuplicateMembers() {
    String setting = "aud=api,aud=userinfo,roles=customer,roles=admin,uid,scope";
    assertMatch(
        setting,
        """
        {"aud":["userinfo","api"],"roles":["admin","customer"],"uid":"user","scope":"arbitrary"}
        """,
        true);
    assertMatch(
        setting,
        """
        {"aud":["api","userinfo"],"roles":["customer","admin"],"uid":"user","scope":"arbitrary"}
        """,
        true);
    assertMatch(
        setting,
        """
        {"aud":["userinfo","api"],"roles":["admin"],"uid":"user","scope":"arbitrary"}
        """,
        false);
    assertMatch(
        setting,
        """
        {"aud":"api","roles":["admin","customer"],"uid":"user","scope":"arbitrary"}
        """,
        false);
    assertMatch(
        setting,
        """
        {"aud":["userinfo","api"],"roles":"admin","uid":"user","scope":"arbitrary"}
        """,
        false);
    assertMatch(
        "azp,azp=spa,uid,scope", "{\"azp\":\"spa\",\"uid\":\"id\",\"scope\":\"arbitrary\"}", true);
    assertMatch(
        "azp,azp=spa,uid,scope",
        "{\"azp\":[\"spa\"],\"uid\":\"id\",\"scope\":\"arbitrary\"}",
        false);
    assertMatch("uid,scope", "{\"uid\":[\"id\"],\"scope\":\"arbitrary\"}", false);
    assertMatch("uid,scope", "{\"uid\":\"id\",\"scope\":[\"arbitrary\"]}", false);
    assertMatch("aud=api", "{\"aud\":\"api\",\"aud\":\"api\"}", false);
    assertMatch("aud=api", "{\"aud\":\"api\",\"extra\":{\"a\":1,\"a\":2}}", false);
    assertMatch("aud=api", "{\"aud\":\"api\"}{}", false);
    assertMatch("aud=api", "[]", false);
  }

  private void assertMatch(String setting, String claims, boolean expected) {
    assertThat(
            new AccessTokenCheck(setting, mapper).matches(claims.getBytes(StandardCharsets.UTF_8)))
        .as("%s with %s", setting, claims)
        .isEqualTo(expected);
  }
}

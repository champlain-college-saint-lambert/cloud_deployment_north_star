package example.oidc.configuration;

import java.util.Base64;
import java.util.LinkedHashSet;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;
import tools.jackson.core.JacksonException;
import tools.jackson.core.StreamReadFeature;
import tools.jackson.databind.DeserializationFeature;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectReader;
import tools.jackson.databind.json.JsonMapper;

/** Checks the issuer's access-token-only contract. See docs/adapting-identity-providers.md. */
final class AccessTokenCheck implements OAuth2TokenValidator<Jwt> {
  private static final Pattern CLAIM_NAME = Pattern.compile("[A-Za-z_][A-Za-z0-9_-]*");
  private static final Pattern OUTER_WHITESPACE =
      Pattern.compile("^\\s+|\\s+$", Pattern.UNICODE_CHARACTER_CLASS);
  private static final Pattern NON_WHITESPACE =
      Pattern.compile("\\S", Pattern.UNICODE_CHARACTER_CLASS);
  private final Set<Requirement> requirements;
  private final ObjectReader payloadReader;

  AccessTokenCheck(String setting, JsonMapper mapper) {
    if (setting == null || setting.chars().anyMatch(Character::isISOControl))
      throw invalidSetting();
    Set<Requirement> parsed = new LinkedHashSet<>();
    for (String entry : setting.split(",", -1)) {
      int equals = entry.indexOf('=');
      String claim = trim(equals < 0 ? entry : entry.substring(0, equals));
      String expected = equals < 0 ? null : trim(entry.substring(equals + 1));
      if (!CLAIM_NAME.matcher(claim).matches()
          || (expected != null && !isLiteral(expected))
          || !parsed.add(new Requirement(claim, expected))) {
        throw invalidSetting();
      }
    }
    requirements = Set.copyOf(parsed);
    payloadReader =
        mapper
            .readerFor(JsonNode.class)
            .with(StreamReadFeature.STRICT_DUPLICATE_DETECTION)
            .with(DeserializationFeature.FAIL_ON_TRAILING_TOKENS);
  }

  @Override
  public OAuth2TokenValidatorResult validate(Jwt token) {
    // Nimbus has verified this compact JWT. The raw payload preserves JSON member names and types.
    byte[] payload = Base64.getUrlDecoder().decode(token.getTokenValue().split("\\.", 3)[1]);
    return matches(payload)
        ? OAuth2TokenValidatorResult.success()
        : OAuth2TokenValidatorResult.failure(
            new OAuth2Error("invalid_token", "The access-token purpose check failed.", null));
  }

  boolean matches(byte[] payload) {
    try {
      JsonNode claims = payloadReader.readTree(payload);
      return claims != null
          && claims.isObject()
          && requirements.stream().allMatch(rule -> rule.matches(claims.path(rule.claim())));
    } catch (JacksonException invalidPayload) {
      return false;
    }
  }

  private static String trim(String value) {
    return OUTER_WHITESPACE.matcher(value).replaceAll("");
  }

  private static boolean isLiteral(String value) {
    return !value.isEmpty()
        && value.chars().noneMatch(c -> "=!<>()\"'\\|*?".indexOf(c) >= 0)
        && !value.contains("&&");
  }

  private static IllegalArgumentException invalidSetting() {
    return new IllegalArgumentException("Invalid or missing OIDC_ACCESS_TOKEN_CHECK");
  }

  private record Requirement(String claim, String expected) {
    boolean matches(JsonNode value) {
      if (value.isString()) {
        String text = value.stringValue();
        return NON_WHITESPACE.matcher(text).find() && (expected == null || expected.equals(text));
      }
      if (expected == null || !value.isArray()) return false;
      boolean found = false;
      for (JsonNode item : value) {
        if (!item.isString() || !NON_WHITESPACE.matcher(item.stringValue()).find()) return false;
        if (expected.equals(item.stringValue())) found = true;
      }
      return found;
    }
  }
}

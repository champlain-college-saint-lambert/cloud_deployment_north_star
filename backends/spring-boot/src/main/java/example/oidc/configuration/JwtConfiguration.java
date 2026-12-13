package example.oidc.configuration;

import com.fasterxml.jackson.annotation.JsonProperty;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.RemoteKeySourceException;
import com.nimbusds.jose.jwk.JWK;
import com.nimbusds.jose.jwk.source.JWKSource;
import com.nimbusds.jose.proc.JWSVerificationKeySelector;
import com.nimbusds.jose.proc.SecurityContext;
import java.net.URI;
import java.security.cert.X509Certificate;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.security.oauth2.server.resource.autoconfigure.OAuth2ResourceServerProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jose.jws.SignatureAlgorithm;
import org.springframework.security.oauth2.jwt.BadJwtException;
import org.springframework.security.oauth2.jwt.JoseHeaderNames;
import org.springframework.security.oauth2.jwt.JwtAudienceValidator;
import org.springframework.security.oauth2.jwt.JwtClaimValidator;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtDecoderInitializationException;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtIssuerValidator;
import org.springframework.security.oauth2.jwt.JwtTimestampValidator;
import org.springframework.security.oauth2.jwt.JwtTypeValidator;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.SupplierJwtDecoder;
import org.springframework.web.client.RestClient;
import tools.jackson.databind.json.JsonMapper;

@Configuration(proxyBeanMethods = false)
class JwtConfiguration {
  private static final Duration CLOCK_SKEW = Duration.ofSeconds(30);

  @Bean
  JwtDecoder jwtDecoder(
      OAuth2ResourceServerProperties properties,
      @Value("${demo.client-id}") String clientId,
      @Value("${OIDC_ACCESS_TOKEN_CHECK}") String purposeRules,
      JsonMapper mapper) {
    OAuth2ResourceServerProperties.Jwt jwt = properties.getJwt();
    String issuer = jwt.getIssuerUri();
    URI issuerUri = URI.create(issuer);
    if (!https(issuerUri)
        || issuerUri.getQuery() != null
        || clientId.isBlank()
        || jwt.getAudiences().size() != 1
        || jwt.getAudiences().getFirst().isBlank())
      throw new IllegalArgumentException("Invalid OIDC_ISSUER, OIDC_CLIENT_ID or OIDC_AUDIENCE");

    // Bind the issuer's access-token-only requirements before lazy discovery. See
    // docs/adapting-identity-providers.md.
    AccessTokenCheck purpose = new AccessTokenCheck(purposeRules, mapper);
    JwtDecoder lazy = new SupplierJwtDecoder(() -> decoder(jwt, purpose));
    return encoded -> {
      try {
        return lazy.decode(encoded);
      } catch (JwtDecoderInitializationException | JwtException failure) {
        // Map discovery and signing-key lookup failures to an authentication challenge.
        if (!(failure instanceof JwtDecoderInitializationException)
            && !(failure.getCause() instanceof RemoteKeySourceException)) throw failure;
        throw new BadJwtException("Access token could not be validated.", failure);
      }
    };
  }

  private static NimbusJwtDecoder decoder(
      OAuth2ResourceServerProperties.Jwt jwt, AccessTokenCheck purpose) {
    String issuer = jwt.getIssuerUri();
    // Security 7.2 issuer discovery can pass a plaintext JWKS URI to its HTTP client.
    // Bind the issuer and check HTTPS before handing key retrieval to Nimbus.
    SimpleClientHttpRequestFactory requestFactory = new SimpleClientHttpRequestFactory();
    requestFactory.setConnectTimeout(Duration.ofSeconds(3));
    requestFactory.setReadTimeout(Duration.ofSeconds(6));
    Discovery metadata =
        RestClient.builder()
            .requestFactory(requestFactory)
            .build()
            .get()
            .uri(issuer.replaceAll("/$", "") + "/.well-known/openid-configuration")
            .retrieve()
            .body(Discovery.class);
    if (metadata == null || !issuer.equals(metadata.issuer()) || !https(metadata.jwksUri()))
      throw new IllegalArgumentException("Invalid OIDC discovery issuer or JWKS endpoint");

    Set<JWSAlgorithm> algorithms =
        jwt.getJwsAlgorithms().stream()
            .map(SignatureAlgorithm::valueOf)
            .map(algorithm -> JWSAlgorithm.parse(algorithm.getName()))
            .collect(Collectors.toUnmodifiableSet());
    NimbusJwtDecoder decoder =
        NimbusJwtDecoder.withJwkSetUri(metadata.jwksUri().toString())
            .jwtProcessorCustomizer(
                processor -> {
                  // Keep the trusted, cached key source created by Spring's JWKS URI builder.
                  JWSVerificationKeySelector<SecurityContext> selector =
                      (JWSVerificationKeySelector<SecurityContext>) processor.getJWSKeySelector();
                  JWKSource<SecurityContext> source = selector.getJWKSource();
                  JWKSource<SecurityContext> currentKeys =
                      (match, context) -> {
                        List<JWK> candidates = source.get(match, context);
                        Instant now = Instant.now();
                        return candidates.stream()
                            .filter(key -> certificateIsCurrent(key, now))
                            .toList();
                      };
                  processor.setJWSKeySelector(
                      new JWSVerificationKeySelector<>(
                          algorithms.isEmpty() ? Set.of(JWSAlgorithm.RS256) : algorithms,
                          currentKeys));
                })
            .build();

    JwtTypeValidator type = new JwtTypeValidator("JWT", "at+jwt", "application/at+jwt");
    JwtTimestampValidator lifetime = new JwtTimestampValidator(CLOCK_SKEW);
    lifetime.setAllowEmptyExpiryClaim(false);
    decoder.setJwtValidator(
        new DelegatingOAuth2TokenValidator<>(
            // Nimbus omits unset types; an explicitly empty or blank string still fails validation.
            token ->
                token.getHeaders().containsKey(JoseHeaderNames.TYP)
                    ? type.validate(token)
                    : OAuth2TokenValidatorResult.success(),
            new JwtIssuerValidator(issuer),
            new JwtAudienceValidator(jwt.getAudiences().getFirst()),
            lifetime,
            new JwtClaimValidator<>(
                "sub", value -> value instanceof String subject && !subject.isBlank()),
            purpose));
    return decoder;
  }

  private static boolean certificateIsCurrent(JWK key, Instant now) {
    List<X509Certificate> chain = key.getParsedX509CertChain();
    if (chain == null || chain.isEmpty()) return true;

    X509Certificate certificate = chain.getFirst();
    return !certificate.getNotBefore().toInstant().isAfter(now.plus(CLOCK_SKEW))
        && !certificate.getNotAfter().toInstant().isBefore(now.minus(CLOCK_SKEW));
  }

  private static boolean https(URI uri) {
    return uri != null
        && "https".equals(uri.getScheme())
        && uri.getHost() != null
        && uri.getUserInfo() == null
        && uri.getFragment() == null
        && uri.getPort() != 0
        && uri.getPort() <= 65535;
  }

  private record Discovery(String issuer, @JsonProperty("jwks_uri") URI jwksUri) {}
}

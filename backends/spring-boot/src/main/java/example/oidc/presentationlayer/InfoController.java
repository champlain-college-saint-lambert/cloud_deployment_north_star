package example.oidc.presentationlayer;

import java.util.Map;
import org.springframework.boot.security.oauth2.server.resource.autoconfigure.OAuth2ResourceServerProperties;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestMethod;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class InfoController {
  private final OAuth2ResourceServerProperties settings;

  public InfoController(OAuth2ResourceServerProperties settings) {
    this.settings = settings;
  }

  @RequestMapping(
      value = "/api/info",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Info info() {
    return new Info("Spring Boot", settings.getJwt().getIssuerUri());
  }

  @RequestMapping(
      value = "/api/health",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Map<String, String> health() {
    return Map.of("status", "up");
  }

  record Info(String framework, String provider) {}
}

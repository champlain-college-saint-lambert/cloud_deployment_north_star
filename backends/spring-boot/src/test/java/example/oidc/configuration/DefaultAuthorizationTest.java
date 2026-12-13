package example.oidc.configuration;

import static org.assertj.core.api.Assertions.assertThat;

import example.oidc.DemoApplication;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpResponse.BodyHandlers;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    properties = "OIDC_ACCESS_TOKEN_CHECK=purpose=access",
    classes = {DemoApplication.class, DefaultAuthorizationTest.NewApi.class})
class DefaultAuthorizationTest {
  @LocalServerPort int port;

  @Test
  void newRoutesRequireAuthenticationByDefault() throws Exception {
    try (HttpClient client = HttpClient.newHttpClient()) {
      URI endpoint = URI.create("http://localhost:" + port + "/api/new");
      HttpResponse<Void> denied =
          client.send(HttpRequest.newBuilder(endpoint).GET().build(), BodyHandlers.discarding());
      assertThat(denied.statusCode()).isEqualTo(401);
      assertThat(denied.headers().firstValue("WWW-Authenticate")).contains("Bearer");
    }
  }

  @RestController
  static class NewApi {
    @GetMapping("/api/new")
    String get() {
      return "Authenticated";
    }
  }
}

package example.oidc.presentationlayer;

import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import tools.jackson.databind.json.JsonMapper;

@RestControllerAdvice
public class ApiProblems {
  private final JsonMapper json;

  public ApiProblems(JsonMapper json) {
    this.json = json;
  }

  public void write(HttpServletResponse response, int code) throws IOException {
    response.setStatus(code);
    response.setContentType(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
    if (code == 401) response.setHeader(HttpHeaders.WWW_AUTHENTICATE, "Bearer");
    json.writeValue(response.getOutputStream(), problem(code));
  }

  @ExceptionHandler(Exception.class)
  ResponseEntity<Problem> handle(Exception exception) {
    int status;
    HttpHeaders headers = new HttpHeaders();
    if (exception instanceof ErrorResponse error) {
      status = error.getStatusCode().value();
      headers.addAll(error.getHeaders());
    } else {
      status = 500;
    }
    return ResponseEntity.status(status)
        .headers(headers)
        .contentType(MediaType.APPLICATION_PROBLEM_JSON)
        .body(problem(status));
  }

  private static Problem problem(int code) {
    return new Problem("about:blank", HttpStatus.valueOf(code).getReasonPhrase(), code);
  }

  record Problem(String type, String title, int status) {}
}

package example.oidc.businesslayer;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class MessageServiceTest {
  @Test
  void personalizesTheCustomerMessageWithTheAuthenticatedSubject() {
    assertThat(new MessageService().customerMessage("customer-123"))
        .isEqualTo("This is a customer message for customer-123.");
  }
}

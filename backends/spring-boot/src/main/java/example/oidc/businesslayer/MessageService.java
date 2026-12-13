package example.oidc.businesslayer;

import org.springframework.stereotype.Service;

@Service
public final class MessageService {
  public static final String PUBLIC_MESSAGE = "This is a public message.";
  public static final String PROTECTED_MESSAGE = "This is a protected message.";
  public static final String ADMIN_MESSAGE = "This is an admin message.";

  public String customerMessage(String subject) {
    return "This is a customer message for " + subject + ".";
  }
}

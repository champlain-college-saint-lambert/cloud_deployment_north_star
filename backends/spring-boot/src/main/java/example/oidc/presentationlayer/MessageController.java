package example.oidc.presentationlayer;

import example.oidc.businesslayer.MessageService;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestMethod;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/messages")
public class MessageController {
  private final MessageService messages;

  public MessageController(MessageService messages) {
    this.messages = messages;
  }

  @RequestMapping(
      value = "/public",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Message publicMessage() {
    return new Message(MessageService.PUBLIC_MESSAGE);
  }

  @RequestMapping(
      value = "/protected",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Message protectedMessage() {
    return new Message(MessageService.PROTECTED_MESSAGE);
  }

  @RequestMapping(
      value = "/protected/customer",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Message customer(JwtAuthenticationToken authentication) {
    return new Message(messages.customerMessage(authentication.getToken().getSubject()));
  }

  @RequestMapping(
      value = "/admin",
      method = {RequestMethod.GET, RequestMethod.HEAD})
  Message admin() {
    return new Message(MessageService.ADMIN_MESSAGE);
  }

  record Message(String text) {}
}

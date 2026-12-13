using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using OidcDemo.BusinessLayer;

namespace OidcDemo.PresentationLayer;

[ApiController]
[Route("api/messages")]
public sealed class MessagesController(MessageService messages) : ControllerBase
{
    [AcceptVerbs("GET", "HEAD", Route = "public")]
    [AllowAnonymous]
    public Message Public() => new(MessageService.PublicMessage);

    [AcceptVerbs("GET", "HEAD", Route = "protected")]
    [Authorize]
    public Message Protected() => new(MessageService.ProtectedMessage);

    [AcceptVerbs("GET", "HEAD", Route = "protected/customer")]
    [Authorize(Policy = "ReadCustomer")]
    public Message Customer() => new(messages.CustomerMessage(User.FindFirstValue("sub")!));

    [AcceptVerbs("GET", "HEAD", Route = "admin")]
    [Authorize(Policy = "ReadAdminMessages")]
    public Message Admin() => new(MessageService.AdminMessage);

    public sealed record Message(string Text);
}

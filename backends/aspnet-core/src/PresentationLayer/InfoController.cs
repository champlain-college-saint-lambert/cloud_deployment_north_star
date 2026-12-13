using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using OidcDemo.Configuration;

namespace OidcDemo.PresentationLayer;

[ApiController]
[Route("api")]
public sealed class InfoController(DemoSettings settings) : ControllerBase
{
    [AcceptVerbs("GET", "HEAD", Route = "info")]
    [AllowAnonymous]
    public Info Describe() => new("ASP.NET Core", settings.Issuer);

    [AcceptVerbs("GET", "HEAD", Route = "health")]
    [AllowAnonymous]
    public Health GetHealth() => new("up");

    public sealed record Info(string Framework, string Provider);
    public sealed record Health(string Status);
}

using Microsoft.AspNetCore.Diagnostics;

namespace OidcDemo.PresentationLayer;

public sealed class ApiProblems : IExceptionHandler
{
    private const string MediaType = "application/problem+json";

    public static Task WriteAsync(HttpContext context, int status)
    {
        context.Response.StatusCode = status;
        return context.Response.WriteAsJsonAsync(Body(status), options: null, contentType: MediaType,
            cancellationToken: context.RequestAborted);
    }

    public async ValueTask<bool> TryHandleAsync(HttpContext context, Exception exception, CancellationToken cancellationToken)
    {
        await WriteAsync(context, StatusCodes.Status500InternalServerError);
        return true;
    }

    private static Problem Body(int status) => new("about:blank", Microsoft.AspNetCore.WebUtilities.ReasonPhrases.GetReasonPhrase(status), status);

    private sealed record Problem(string Type, string Title, int Status);
}

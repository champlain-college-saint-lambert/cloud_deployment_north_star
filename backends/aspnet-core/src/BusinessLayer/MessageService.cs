namespace OidcDemo.BusinessLayer;

public sealed class MessageService
{
    public const string PublicMessage = "This is a public message.";
    public const string ProtectedMessage = "This is a protected message.";
    public const string AdminMessage = "This is an admin message.";

    public string CustomerMessage(string subject) => $"This is a customer message for {subject}.";
}

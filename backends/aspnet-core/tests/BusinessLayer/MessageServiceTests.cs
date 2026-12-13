using OidcDemo.BusinessLayer;
using Xunit;

namespace OidcDemo.Tests.BusinessLayer;

public sealed class MessageServiceTests
{
    [Fact]
    public void PersonalizesTheCustomerMessageWithTheAuthenticatedSubject()
    {
        Assert.Equal("This is a customer message for customer-123.",
            new MessageService().CustomerMessage("customer-123"));
    }
}

using Tessera;
using Xunit;

namespace Tessera.Tests;

public class GreeterTests
{
    [Fact]
    public void GetMessage_ReturnsExpectedValue()
    {
        var message = Greeter.GetMessage();

        Assert.Equal("Tessera build pipeline is running.", message);
    }
}

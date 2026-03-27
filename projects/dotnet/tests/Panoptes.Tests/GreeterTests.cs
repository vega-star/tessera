using Panoptes;
using Xunit;

namespace Panoptes.Tests;

public class GreeterTests
{
    [Fact]
    public void GetMessage_ReturnsExpectedValue()
    {
        var message = Greeter.GetMessage();

        Assert.Equal("Panoptes build pipeline is running.", message);
    }
}

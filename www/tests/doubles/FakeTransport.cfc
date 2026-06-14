component {

    function init() {
        variables.nextResponse = { statusCode: 200, contentType: "image/png", body: "" };
        variables.lastRequest  = {};
        variables.callCount    = 0;
        return this;
    }

    function setResponse( required struct response ) {
        variables.nextResponse = arguments.response;
        return this;
    }

    function getLastRequest() {
        return variables.lastRequest;
    }

    function getCallCount() {
        return variables.callCount;
    }

    function send( required string method, required string url, struct headers = {}, any body = "" ) {
        variables.callCount++;
        variables.lastRequest = {
            method : arguments.method,
            url    : arguments.url,
            headers: arguments.headers,
            body   : arguments.body
        };
        return variables.nextResponse;
    }

}

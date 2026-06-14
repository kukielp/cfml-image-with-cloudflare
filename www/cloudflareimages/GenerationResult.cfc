component {

    function init( required any binary, string mimeType = "image/png", string model = "" ) {
        variables.binary   = arguments.binary;
        variables.mimeType = arguments.mimeType;
        variables.model    = arguments.model;
        return this;
    }

    function getBinary() {
        return variables.binary;
    }

    function getMimeType() {
        return variables.mimeType;
    }

    function getModel() {
        return variables.model;
    }

    function toBase64() {
        return binaryEncode( variables.binary, "base64" );
    }

    function toFile( required string path ) {
        fileWrite( arguments.path, variables.binary );
        return arguments.path;
    }

}

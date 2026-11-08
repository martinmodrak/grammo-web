port module Main exposing (main)

import Browser
import Browser.Events
import Compiler exposing (CompileResult(..))
import Html exposing (Html, button, div, h2, pre, text)
import Html.Attributes exposing (class, id, property)
import Html.Events exposing (on, onClick)
import Json.Decode as Decode
import Json.Encode as Encode


port compile : String -> Cmd msg


port compiled : (Encode.Value -> msg) -> Sub msg


main : Program () Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }


type alias Model =
    { source : String
    , result : Maybe CompileResult
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { source = "", result = Nothing }, Cmd.none )


type Msg
    = SourceChanged String
    | CompileRequested
    | GotResult Encode.Value


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        SourceChanged source ->
            ( { model | source = source }, Cmd.none )

        CompileRequested ->
            ( model, compile model.source )

        GotResult value ->
            ( { model | result = Just (Compiler.fromValue value) }, Cmd.none )


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ compiled GotResult
        , Browser.Events.onKeyDown compileShortcut
        ]


view : Model -> Html Msg
view model =
    let
        ( code, diagnostics ) =
            case model.result of
                Nothing ->
                    ( "", [] )

                Just (Compiled success) ->
                    ( success.code, success.warnings )

                Just (Failed errors) ->
                    ( "", errors )
    in
    div [ class "layout" ]
        [ div [ class "pane" ]
            [ h2 [] [ text "Grammo" ]
            , codeEditor model.source
            , button [ onClick CompileRequested ] [ text "Compile" ]
            ]
        , div [ class "pane" ]
            [ h2 [] [ text "Stan code" ]
            , outputEditor code
            , h2 [] [ text "Errors" ]
            , pre [ id "errors" ] [ text (String.join "\n\n" diagnostics) ]
            ]
        ]


codeEditor : String -> Html Msg
codeEditor source =
    Html.node "code-editor"
        [ property "value" (Encode.string source)
        , on "editor-change" (Decode.map SourceChanged (Decode.field "detail" Decode.string))
        ]
        []


outputEditor : String -> Html Msg
outputEditor code =
    Html.node "code-editor"
        [ id "code"
        , property "readonly" (Encode.bool True)
        , property "value" (Encode.string code)
        ]
        []


{-| Succeeds only for Ctrl+Enter or Cmd+Enter. A failed decoder sends no message.
-}
compileShortcut : Decode.Decoder Msg
compileShortcut =
    Decode.map3
        (\key ctrl meta ->
            if key == "Enter" && (ctrl || meta) then
                Decode.succeed CompileRequested

            else
                Decode.fail "Not the compile shortcut"
        )
        (Decode.field "key" Decode.string)
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "metaKey" Decode.bool)
        |> Decode.andThen identity

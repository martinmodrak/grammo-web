port module Main exposing (main)

import Browser
import Browser.Events
import Compiler exposing (CompileResult(..))
import Html exposing (Html, button, div, h2, option, pre, select, text)
import Html.Attributes exposing (attribute, class, id, property, value)
import Html.Events exposing (on, onClick, onInput)
import Json.Decode as Decode
import Json.Encode as Encode


port compile : String -> Cmd msg


port compiled : (Encode.Value -> msg) -> Sub msg


main : Program (List Example) Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }


type alias Example =
    { name : String
    , source : String
    }


type alias Model =
    { examples : List Example
    , source : String
    , result : Maybe CompileResult
    }


init : List Example -> ( Model, Cmd Msg )
init examples =
    ( { examples = examples, source = "", result = Nothing }, Cmd.none )


type Msg
    = SourceChanged String
    | CompileRequested
    | ExampleChosen String
    | GotResult Encode.Value


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        SourceChanged source ->
            ( { model | source = source }, Cmd.none )

        CompileRequested ->
            ( model, compile model.source )

        ExampleChosen name ->
            case List.filter (\example -> example.name == name) model.examples of
                example :: _ ->
                    ( { model | source = example.source }, compile example.source )

                [] ->
                    ( model, Cmd.none )

        GotResult payload ->
            ( { model | result = Just (Compiler.fromValue payload) }, Cmd.none )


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
            , div [ class "toolbar" ]
                [ button [ onClick CompileRequested ] [ text "Compile" ]
                , examplePicker model.examples
                ]
            ]
        , div [ class "pane" ]
            [ h2 [] [ text "Stan code" ]
            , outputEditor code
            , h2 [] [ text "Errors" ]
            , pre [ id "errors" ] [ text (String.join "\n\n" diagnostics) ]
            ]
        ]


{-| Works as a menu: `value ""` returns it to the placeholder after each choice,
so the same example can be chosen again.
-}
examplePicker : List Example -> Html Msg
examplePicker examples =
    select [ attribute "aria-label" "Load an example", value "", onInput ExampleChosen ]
        (option [ attribute "value" "" ] [ text "Load an example…" ]
            :: List.map (\example -> option [ value example.name ] [ text example.name ]) examples
        )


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

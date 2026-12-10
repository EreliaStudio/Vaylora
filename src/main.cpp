#include "world_widget.hpp"
#ifdef VLR_ENABLE_MACROS
#include "debug/macro_runner.hpp"
#endif

int main(int argc, char** argv)
{
	try
	{
		const auto bind=[](const char* name,spk::Keyboard::Key key){
            vlr::Services::ActionMapper.addControl(name,{{spk::ActionInput::Key{key,spk::InputState::Down}}});
        };
        bind("ToggleDebugScreen",spk::Keyboard::F7);
        bind("MoveForward",spk::Keyboard::Z);
        bind("MoveBack",spk::Keyboard::S);
        bind("MoveLeft",spk::Keyboard::Q);
        bind("MoveRight",spk::Keyboard::D);
        bind("RotateCameraLeft",spk::Keyboard::A);
        bind("RotateCameraRight",spk::Keyboard::E);
        bind("ToggleCameraMode",spk::Keyboard::F);
        spk::ArgumentParser arguments;
        arguments.setSynopsis("Vaylora [--config=path]");
        arguments.addOption({"config", 'c', "Configuration file", 1, "resources/config/config.json"});
#ifdef VLR_ENABLE_MACROS
        arguments.addOption({"macro-file", 'm', "Debug macro scenario file", 1});
        arguments.addOption({"macro-output", 'o', "Macro output directory", 1, "gameplay-captures"});
#endif
        arguments.addOption({"help", 'h', "Show help"});
        arguments.parse(argc, argv);
        if (arguments.has("help")) { arguments.printHelp(); return EXIT_SUCCESS; }
        const auto& option = arguments.get("config");
        const std::filesystem::path configPath = option.values.empty()
            ? option.defaultValue.value_or("resources/config/config.json")
            : option.values.front();
        vlr::Configuration::InitializeDefault(configPath);
        const auto configuration = vlr::Configuration::load(configPath);
        vlr::Services::Translator.append(configuration.i18n);
#ifdef VLR_ENABLE_MACROS
        if(arguments.has("macro-file")) {
            const auto& file=arguments.get("macro-file").values;
            const auto& out=arguments.get("macro-output").values;
            if(file.empty()) throw std::runtime_error("--macro-file requires a path");
            return vlr::debug::runMacro(file.front(),out.empty()?"gameplay-captures":out.front(),configuration.world);
        }
#endif
        spk::Application application;
		auto &window = application.createWindow("character movement", {.title = vlr::Services::Translator.translate("window.title"), .area = {.anchor = {100, 100}, .size = vlr::Resolution}});
		vlr::WorldWidget showcase(&window.root(),{},configuration.world);
		return application.run();
	} catch (const std::exception &error)
	{
		std::cerr << "Traversal showcase failed: " << error.what() << '\n';
		return EXIT_FAILURE;
	}
}
